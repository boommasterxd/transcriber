#include "shortcuts.h"

#include <X11/XKBlib.h>
#include <gdk/gdkx.h>
#undef Success
#include <algorithm>
#include <map>
#include <utility>
#include <vector>

#include "channel_values.h"
#include "shortcut_portal.h"

namespace {
struct Grab {
  unsigned key;
  unsigned modifiers;
  std::string action;
  bool operator==(const Grab& other) const {
    return key == other.key && modifiers == other.modifiers;
  }
};

bool Parse(Display* display, const char* input, Grab* grab) {
  g_auto(GStrv) tokens = g_strsplit(input, "+", 6);
  grab->modifiers = 0;
  for (int i = 0; tokens[i]; ++i) {
    const std::string key = tokens[i];
    if (!tokens[i + 1]) {
      grab->key = XKeysymToKeycode(display, XStringToKeysym(key.c_str()));
      return grab->key != 0;
    }
    if (key == "CTRL")
      grab->modifiers |= ControlMask;
    else if (key == "ALT")
      grab->modifiers |= Mod1Mask;
    else if (key == "SHIFT")
      grab->modifiers |= ShiftMask;
    else if (key == "LOGO")
      grab->modifiers |= Mod4Mask;
    else
      return false;
  }
  return false;
}

bool Contains(const std::vector<Grab>& list, const Grab& key) {
  return std::find(list.begin(), list.end(), key) != list.end();
}
}  // namespace

// XGrabKey registers only the two explicitly assigned shortcuts. A GDK filter
// for our passive grabs leaves all normal text input with the focused client.
struct Shortcuts::XGrab {
  explicit XGrab(HotkeyHandler callback) : handler(std::move(callback)) {
    display = GDK_DISPLAY_XDISPLAY(gdk_display_get_default());
    root = DefaultRootWindow(display);
    active_window = XInternAtom(display, "_NET_ACTIVE_WINDOW", False);
    ignored = XkbKeysymToModifiers(display, XK_Num_Lock) |
              XkbKeysymToModifiers(display, XK_Scroll_Lock) | LockMask;
    ignored &= ~(ControlMask | Mod1Mask | Mod4Mask | ShiftMask);
    gdk_window_add_filter(nullptr, Filter, this);
  }

  ~XGrab() {
    gdk_window_remove_filter(nullptr, Filter, this);
    if (pending) g_source_remove(pending);
    Detach();
    if (watching_root) Watch(root, PropertyChangeMask, false);
  }

  static GdkFilterReturn Filter(GdkXEvent* raw, GdkEvent*, gpointer data) {
    auto* self = static_cast<XGrab*>(data);
    auto* event = static_cast<XEvent*>(raw);
    if ((event->type == PropertyNotify &&
         event->xproperty.window == self->root &&
         event->xproperty.atom == self->active_window) ||
        (event->type == FocusOut && event->xfocus.window == self->focus)) {
      self->Schedule();
    }
    if ((event->type != KeyPress && event->type != KeyRelease) ||
        (event->xkey.window != self->focus &&
         event->xkey.window != self->pressed &&
         !self->controls_down.count(event->xkey.keycode)) ||
        event->xkey.send_event) {
      return GDK_FILTER_CONTINUE;
    }
    return self->Key(event->xkey) ? GDK_FILTER_REMOVE : GDK_FILTER_CONTINUE;
  }

  bool Key(const XKeyEvent& event) {
    if (event.type == KeyRelease && event.keycode == down) {
      if (Repeats(event)) return true;
      down = 0;
      pressed = None;
      if (dictating)
        handler("release", static_cast<guint32>(event.time - time));
      return true;
    }
    if (ControlKey(event)) return true;
    if (event.type != KeyPress || down) return event.keycode == down;
    for (const auto& key : grabs) {
      if (key.key != event.keycode ||
          key.modifiers != (event.state & 255 & ~ignored))
        continue;
      down = event.keycode;
      pressed = event.window;
      time = event.time;
      dictating = key.action == "press";
      handler(key.action, 0);
      return true;
    }
    return false;
  }

  bool Repeats(const XKeyEvent& release) {
    if (!XEventsQueued(display, QueuedAfterReading)) return false;
    XEvent next;
    XPeekEvent(display, &next);
    return next.type == KeyPress && next.xkey.time == release.time &&
           next.xkey.keycode == release.keycode;
  }

  // A pause or discard chord can arrive through the active press-to-talk grab.
  bool ControlKey(const XKeyEvent& event) {
    const auto held = controls_down.find(event.keycode);
    if (held != controls_down.end() && held->second == event.window) {
      if (event.type == KeyRelease && !Repeats(event)) controls_down.erase(held);
      return true;
    }
    if (event.type != KeyPress) return false;
    for (const auto& key : grabs) {
      if ((key.action == "shortcutPause" || key.action == "shortcutDiscard") &&
          key.key == event.keycode &&
          key.modifiers == (event.state & 255 & ~ignored)) {
        controls_down[event.keycode] = event.window;
        handler(key.action, 0);
        return true;
      }
    }
    return false;
  }

  bool Set(Window target, const Grab& key, bool bind) {
    GdkDisplay* gdk = gdk_display_get_default();
    gdk_x11_display_error_trap_push(gdk);
    unsigned locks = ignored;
    for (;;) {
      if (bind) {
        XGrabKey(display, key.key, key.modifiers | locks, target, False,
                 GrabModeAsync, GrabModeAsync);
      } else {
        XUngrabKey(display, key.key, key.modifiers | locks, target);
      }
      if (!locks) break;
      locks = (locks - 1) & ignored;
    }
    return gdk_x11_display_error_trap_pop(gdk) == 0;
  }

  bool Watch(Window target, long mask, bool enable) {
    auto* gdk = gdk_display_get_default();
    gdk_x11_display_error_trap_push(gdk);
    XWindowAttributes attr{};
    const bool success = XGetWindowAttributes(display, target, &attr);
    const bool change = enable != ((attr.your_event_mask & mask) != 0);
    if (success && change) {
      XSelectInput(
          display, target,
          enable ? attr.your_event_mask | mask : attr.your_event_mask & ~mask);
    }
    return gdk_x11_display_error_trap_pop(gdk) == 0 && success && change;
  }

  void Schedule() {
    if (pending || grabs.empty()) return;
    pending = g_idle_add_full(
        G_PRIORITY_HIGH_IDLE,
        [](gpointer data) -> gboolean {
          auto* self = static_cast<XGrab*>(data);
          self->pending = 0;
          self->Attach();
          return G_SOURCE_REMOVE;
        },
        this, nullptr);
  }

  void Detach() {
    if (focus == None) return;
    for (const auto& key : grabs) Set(focus, key, false);
    if (watching_focus) Watch(focus, FocusChangeMask, false);
    watching_focus = false;
    focus = None;
  }

  Window CurrentFocus() const {
    Window current = None;
    int revert;
    XGetInputFocus(display, &current, &revert);
    return current == None || current == PointerRoot ? root : current;
  }

  // Grabbing on the root sends the editor a synthetic focus-out for the
  // duration of a hold. Move the two passive grabs with keyboard focus
  // instead, so a real focus-out can always revoke the session immediately.
  void Attach() {
    if (grabs.empty()) return;
    const Window current = CurrentFocus();
    if (current == focus) return;
    Detach();
    focus = current;
    watching_focus = Watch(focus, FocusChangeMask, true);
    for (const auto& key : grabs) {
      if (!Set(focus, key, true)) Set(focus, key, false);
    }
    // GTK may hand focus from the top-level to its input proxy between
    // XGetInputFocus and XSelectInput. Recover that missed FocusOut once
    // the watch is installed, without polling during normal use.
    if (CurrentFocus() != focus) Schedule();
  }

  bool Bind(FlValue* args) {
    std::vector<Grab> next;
    for (const auto& [id, action] : {
             std::pair{"dictate", "press"}, std::pair{"show", "show"},
             std::pair{"pause", "shortcutPause"},
             std::pair{"discard", "shortcutDiscard"}}) {
      const auto* name = Label(args, id);
      if (!*name) continue;
      Grab key{};
      if (!Parse(display, name, &key) || Contains(next, key)) return false;
      key.action = action;
      next.push_back(key);
    }
    Detach();
    bool available = true;
    for (const auto& key : next) {
      if (!Set(root, key, true)) available = false;
      Set(root, key, false);
    }
    if (available) grabs = std::move(next);
    if (!grabs.empty() && !watching_root) {
      watching_root = Watch(root, PropertyChangeMask, true);
    }
    Attach();
    return available;
  }

  HotkeyHandler handler;
  Display* display;
  Window root;
  Window focus = None;
  Window pressed = None;
  std::map<unsigned, Window> controls_down;
  Atom active_window;
  guint pending = 0;
  bool watching_root = false;
  bool watching_focus = false;
  unsigned ignored;
  unsigned down = 0;
  Time time = 0;
  bool dictating = false;
  std::vector<Grab> grabs;
};

Shortcuts::Shortcuts(HotkeyHandler handler, ShortcutsChanged changed) {
  if (GDK_IS_X11_DISPLAY(gdk_display_get_default()) &&
      g_strcmp0(g_getenv("XDG_SESSION_TYPE"), "wayland") != 0 &&
      !g_getenv("WAYLAND_DISPLAY")) {
    x11_ = std::make_unique<XGrab>(std::move(handler));
  } else {
    portal_ = std::make_shared<Portal>(std::move(handler), std::move(changed));
  }
}

Shortcuts::~Shortcuts() = default;

std::string Shortcuts::TakeActivation() {
  return portal_ ? portal_->TakeActivation() : "";
}

void Shortcuts::Bind(FlMethodCall* call) {
  if (portal_) return portal_->Bind(call);
  if (!x11_->Bind(fl_method_call_get_args(call)))
    return Failure(call, "shortcut");
  g_autoptr(FlValue) result = fl_value_new_map();
  auto* args = fl_method_call_get_args(call);
  if (*Label(args, "dictate") || *Label(args, "show") ||
      *Label(args, "pause") || *Label(args, "discard")) {
    fl_value_set_string_take(result, "direct", fl_value_new_string("true"));
  }
  Success(call, result);
}

void Shortcuts::Configure(FlMethodCall* call) {
  if (portal_) return portal_->Configure(call);
  Failure(call, "portal");
}
