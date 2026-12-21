#include "gnome_selection.h"

#include <dlfcn.h>
#include <gdk/gdkx.h>

#include <memory>
#include <string>
#include <utility>

namespace paste {
namespace {
// A native owner is represented by Mutter's own input-only X11 window.
// Check the server-assigned resource ranges, not a window title or PID
// property. Without XRes we cannot identify that bridge reliably.
bool SameClient(Display* display, Window bridge, Window wm) {
  struct Client {
    XID base;
    XID mask;
  };
  using Query = Status (*)(Display*, int*, Client**);
  static auto* library = dlopen("libXRes.so.1", RTLD_LAZY | RTLD_LOCAL);
  static auto query = library ? reinterpret_cast<Query>(
                                    dlsym(library, "XResQueryClients"))
                              : nullptr;
  if (!query || !wm || wm == bridge) return false;
  int count = 0;
  Client* clients = nullptr;
  if (!query(display, &count, &clients)) return false;
  bool same = false;
  for (int i = 0; i < count; ++i) {
    const auto& client = clients[i];
    if ((bridge & ~client.mask) == client.base &&
        (wm & ~client.mask) == client.base) {
      same = true;
      break;
    }
  }
  XFree(clients);
  return same;
}

bool IsBridge(Display* display, Window owner) {
  XWindowAttributes attrs{};
  if (!XGetWindowAttributes(display, owner, &attrs) ||
      attrs.c_class != InputOnly || !attrs.override_redirect)
    return false;
  const auto name = "WM_S" + std::to_string(DefaultScreen(display));
  const auto wm = XGetSelectionOwner(display, XInternAtom(display, name.c_str(), False));
  return SameClient(display, owner, wm);
}

// After a native copy is cleared, Mutter can keep its X11 selection window.
// Its TARGETS handler sends an explicit negative SelectionNotify only when
// the native selection has no MIME types. A timeout is never proof of this.
struct Request {
  GdkDisplay* display;
  Display* x11;
  Window bridge;
  Atom selection;
  Atom targets;
  Window window;
  std::function<void(bool)> reply;
  guint timer = 0;

  static GdkFilterReturn Filter(GdkXEvent* raw, GdkEvent*, gpointer data) {
    auto* self = static_cast<Request*>(data);
    auto& event = static_cast<XEvent*>(raw)->xselection;
    if (event.type != SelectionNotify || event.display != self->x11 ||
        event.requestor != self->window || event.selection != self->selection ||
        event.target != self->targets)
      return GDK_FILTER_CONTINUE;
    self->Finish(event.send_event && event.property == None);
    return GDK_FILTER_REMOVE;
  }

  void Finish(bool empty) {
    std::unique_ptr<Request> release(this);
    gdk_window_remove_filter(nullptr, Filter, this);
    if (timer) g_source_remove(timer);
    gdk_x11_display_error_trap_push(display);
    XDestroyWindow(x11, window);
    const auto current = XGetSelectionOwner(x11, selection);
    const bool valid = empty && current == bridge && IsBridge(x11, bridge);
    reply(!gdk_x11_display_error_trap_pop(display) && valid);
  }

  void Send() {
    gdk_window_add_filter(nullptr, Filter, this);
    timer = g_timeout_add(200, [](gpointer data) -> gboolean {
      auto* request = static_cast<Request*>(data);
      request->timer = 0;
      request->Finish(false);
      return G_SOURCE_REMOVE;
    }, this);
    XConvertSelection(x11, selection, targets, targets, window, CurrentTime);
    XFlush(x11);
  }
};
}  // namespace

void CheckGnomeEmpty(GdkDisplay* display, std::function<void(bool)> reply) {
  auto* screen = gdk_display_get_default_screen(display);
  if (g_strcmp0(gdk_x11_screen_get_window_manager_name(screen), "GNOME Shell"))
    return reply(false);
  auto* x11 = GDK_DISPLAY_XDISPLAY(display);
  int opcode, first, error;
  if (!XQueryExtension(x11, "XWAYLAND", &opcode, &first, &error))
    return reply(false);
  gdk_x11_display_error_trap_push(display);
  const auto selection = XInternAtom(x11, "CLIPBOARD", False);
  const auto owner = XGetSelectionOwner(x11, selection);
  const bool bridge = owner && IsBridge(x11, owner);
  if (gdk_x11_display_error_trap_pop(display) || !selection) return reply(false);
  if (!owner || !bridge) return reply(!owner);
  const auto window = XCreateSimpleWindow(x11, DefaultRootWindow(x11), 0, 0,
                                          1, 1, 0, 0, 0);
  auto* request = new Request{display, x11, owner, selection,
                              XInternAtom(x11, "TARGETS", False), window,
                              std::move(reply)};
  request->Send();
}
}  // namespace paste
