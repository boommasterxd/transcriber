#pragma once

#include <X11/Xatom.h>
#include <gdk/gdkx.h>

#include <functional>

#include "clipboard_formats.h"

namespace paste {
// GTK 3 materializes a selection before handing it to the caller. Request
// properties on a private window instead, with one deadline for all formats.
class X11Snapshot {
 public:
  explicit X11Snapshot(Display* display)
      : display_(display),
        selection_(AtomFor("CLIPBOARD")),
        owner_(XGetSelectionOwner(display_, selection_)),
        window_(XCreateSimpleWindow(display_, DefaultRootWindow(display_),
                                    0, 0, 1, 1, 0, 0, 0)),
        property_(AtomFor("_TRANSCRIBER_SNAPSHOT")) {
    XSelectInput(display_, window_, PropertyChangeMask);
    gdk_window_add_filter(nullptr, Filter, this);
    timer_ = g_timeout_add(2500, Expire, this);
  }

  ~X11Snapshot() {
    if (timer_) g_source_remove(timer_);
    gdk_window_remove_filter(nullptr, Filter, this);
    XDestroyWindow(display_, window_);
    XFlush(display_);
  }

  bool Read(Selection& saved, const std::function<bool()>& valid) {
    if (!owner_) return true;
    const auto plan = Formats();
    if (!plan) return false;
    for (const auto& type : *plan) {
      if (!valid() || !Current() || !Request(AtomFor(type.c_str()))) return false;
      auto bytes = std::make_shared<std::string>();
      if (!ReadBytes(*bytes, Limit(type)) || !Valid(type, *bytes)) return false;
      Save(saved, type, std::move(bytes));
    }
    return Current();
  }

 private:
  struct Property {
    Atom type = None;
    int format = 0;
    unsigned long count = 0;
    unsigned char* data = nullptr;
    ~Property() { if (data) XFree(data); }
  };

  Atom AtomFor(const char* name) const { return XInternAtom(display_, name, False); }

  bool Current() const {
    return timer_ && XGetSelectionOwner(display_, selection_) == owner_;
  }

  static gboolean Expire(gpointer data) {
    static_cast<X11Snapshot*>(data)->timer_ = 0;
    return G_SOURCE_REMOVE;
  }

  static GdkFilterReturn Filter(GdkXEvent* raw, GdkEvent*, gpointer data) {
    auto& self = *static_cast<X11Snapshot*>(data);
    const auto& event = *static_cast<XEvent*>(raw);
    if (event.xany.display != self.display_ || event.xany.window != self.window_)
      return GDK_FILTER_CONTINUE;
    if (event.type == SelectionNotify && event.xselection.target == self.target_ &&
        event.xselection.selection == self.selection_) {
      self.notified_ = true;
      self.accepted_ = event.xselection.property == self.property_;
    }
    if (event.type == PropertyNotify && event.xproperty.atom == self.property_ &&
        event.xproperty.state == PropertyNewValue)
      self.available_ = true;
    return GDK_FILTER_REMOVE;
  }

  bool Request(Atom target) {
    target_ = target;
    notified_ = accepted_ = false;
    XConvertSelection(display_, selection_, target, property_, window_, CurrentTime);
    XFlush(display_);
    while (timer_ && !notified_) g_main_context_iteration(nullptr, TRUE);
    return accepted_ && Current();
  }

  bool Fetch(Property& value, size_t words) {
    unsigned long rest = 0;
    available_ = false;
    const int result = XGetWindowProperty(
        display_, window_, property_, 0, static_cast<long>(words), True,
        AnyPropertyType, &value.type, &value.format, &value.count, &rest, &value.data);
    return result == Success && !rest && value.type != None;
  }

  std::optional<Targets> Formats() {
    if (!Request(AtomFor("TARGETS"))) return std::nullopt;
    Property types;
    if (!Fetch(types, kMaxTypes) || types.type != XA_ATOM ||
        types.format != 32 || !types.count) return std::nullopt;
    auto* atoms = reinterpret_cast<Atom*>(types.data);
    std::vector<char*> names(types.count, nullptr);
    const auto ok = XGetAtomNames(display_, atoms, static_cast<int>(types.count),
                                  names.data());
    auto plan = ok ? Plan(names.data(), names.size(), "UTF8_STRING") : std::nullopt;
    for (auto* name : names) if (name) XFree(name);
    return plan;
  }

  // A 32-bit property can occupy twice its wire size in Xlib. Check the
  // representation first, then cap the real read even if the owner changes it.
  bool Fits(size_t remaining, Atom incr) {
    Property header;
    unsigned long bytes = 0;
    const auto result = XGetWindowProperty(
        display_, window_, property_, 0, 0, False, AnyPropertyType,
        &header.type, &header.format, &header.count, &bytes, &header.data);
    if (result != Success || header.type == None) return false;
    if (header.type == incr) return header.format == 32 && bytes == 4;
    return header.format == 8 && bytes <= remaining;
  }

  static bool ValidIncrement(const Property& part, size_t limit) {
    return part.format == 32 && part.count == 1 &&
           *reinterpret_cast<const unsigned long*>(part.data) <= limit;
  }

  bool ReadBytes(std::string& bytes, size_t limit) {
    bool incremental = false;
    const auto incr = AtomFor("INCR");
    do {
      Property part;
      const auto remaining = limit - bytes.size();
      if (!Fits(remaining, incr) || !Fetch(part, (remaining + 3) / 4)) return false;
      if (!incremental && part.type == incr) {
        if (!ValidIncrement(part, limit)) return false;
        incremental = true;
      } else {
        if (part.format != 8 || part.count > remaining) return false;
        if (!part.count) return true;
        bytes.append(reinterpret_cast<const char*>(part.data), part.count);
        if (!incremental) return true;
      }
      // Fetch deleted the property, acknowledging exactly one INCR chunk.
      while (timer_ && !available_) g_main_context_iteration(nullptr, TRUE);
    } while (Current());
    return false;
  }

  Display* display_;
  Atom selection_;
  Window owner_;
  Window window_;
  Atom property_;
  Atom target_ = None;
  guint timer_ = 0;
  bool notified_ = false;
  bool accepted_ = false;
  bool available_ = false;
};
}  // namespace paste
