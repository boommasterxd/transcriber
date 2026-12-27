#include "editor_window.h"

#include <X11/Xatom.h>
#include <gdk/gdkx.h>

#include "wayland_desktop.h"
#include "x11_client.h"
#include "xwayland_display.h"

namespace field {
namespace {
unsigned long Property(Display* display, Window window, Atom key, Atom type) {
  if (!window || !key) return 0;
  Atom actual = None;
  int format = 0;
  unsigned long count = 0, remaining = 0;
  unsigned char* data = nullptr;
  const int status = XGetWindowProperty(display, window, key, 0, 1, False, type,
                                        &actual, &format, &count, &remaining,
                                        &data);
  const bool valid = status == Success && actual == type && format == 32 &&
                     count == 1 && !remaining && data;
  const auto value = valid ? *reinterpret_cast<unsigned long*>(data) : 0;
  if (data) XFree(data);
  return value;
}

Window Parent(Display* display, Window window) {
  Window root = None, parent = None;
  Window* children = nullptr;
  unsigned int count = 0;
  const auto ok = XQueryTree(display, window, &root, &parent, &children, &count);
  if (children) XFree(children);
  return ok ? parent : None;
}

bool OwnsFocus(Display* display, Window client) {
  Window focus = None;
  int revert = 0;
  XGetInputFocus(display, &focus, &revert);
  for (int i = 0; i < 32 && focus && focus != PointerRoot; ++i) {
    if (focus == client) return true;
    if (focus == DefaultRootWindow(display)) break;
    focus = Parent(display, focus);
  }
  return false;
}

// GTK 4 sends key events to a window of class InputOnly directly below
// the top level. Do not accept a child embedded from another X11 client.
bool KeyboardWindow(Display* display, Window window, Window active) {
  if (!active) return false;
  if (active == window) return true;
  XWindowAttributes attrs{};
  return XGetWindowAttributes(display, window, &attrs) &&
         attrs.c_class == InputOnly && attrs.map_state == IsViewable &&
         Parent(display, window) == active &&
         SameX11Client(display, window, active);
}

struct Owners {
  unsigned long frame = 0;
  unsigned long client = 0;
};

Owners FocusedPair(Display* display) {
  const auto marker = XInternAtom(display, "_MUTTER_FRAME_FOR", True);
  if (!marker) return {};
  const auto root = DefaultRootWindow(display);
  const auto active = XInternAtom(display, "_NET_ACTIVE_WINDOW", True);
  const auto client = Property(display, root, active, XA_WINDOW);
  if (!client || client == root) return {};
  const auto frame = Parent(display, client);
  if (!frame || frame == root ||
      Property(display, frame, marker, XA_WINDOW) != client ||
      !OwnsFocus(display, client))
    return {};
  const auto pid = XInternAtom(display, "_NET_WM_PID", True);
  return {Property(display, frame, pid, XA_CARDINAL),
          Property(display, client, pid, XA_CARDINAL)};
}
}  // namespace

bool ActiveX11Client(unsigned long window, guint pid) {
  auto* gdk = gdk_display_get_default();
  if (!window || !pid || !GDK_IS_X11_DISPLAY(gdk)) return false;
  auto* display = GDK_DISPLAY_XDISPLAY(gdk);
  const auto active = XInternAtom(display, "_NET_ACTIVE_WINDOW", True);
  const auto owner = XInternAtom(display, "_NET_WM_PID", True);
  gdk_x11_display_error_trap_push(gdk);
  const auto client =
      Property(display, DefaultRootWindow(display), active, XA_WINDOW);
  const bool same = KeyboardWindow(display, window, client) &&
                    Property(display, client, owner, XA_CARDINAL) == pid;
  return !gdk_x11_display_error_trap_pop(gdk) && same;
}

// Mutter can announce both the window and its title bar as active. Never
// resolve two unrelated applications by event order, name or PID alone.
bool DecorationOf(AtspiAccessible* frame, AtspiAccessible* client) {
  if (!frame || !client || ATSPI_OBJECT(frame)->app == ATSPI_OBJECT(client)->app)
    return false;
  // The target may be an XWayland client even when our own window is native.
  auto* gdk = gdk_display_get_default();
  if (GDK_IS_WAYLAND_DISPLAY(gdk) && IsDesktop("GNOME"))
    gdk = XWaylandDisplay();
  if (!gdk || !GDK_IS_X11_DISPLAY(gdk)) return false;
  gdk_x11_display_error_trap_push(gdk);
  const auto owners = FocusedPair(GDK_DISPLAY_XDISPLAY(gdk));
  if (gdk_x11_display_error_trap_pop(gdk) || !owners.frame || !owners.client ||
      owners.frame == owners.client)
    return false;
  return atspi_accessible_get_process_id(frame, nullptr) == owners.frame &&
         atspi_accessible_get_process_id(client, nullptr) == owners.client &&
         atspi_accessible_get_role(frame, nullptr) == ATSPI_ROLE_FRAME &&
         Toolkit(frame) == "GTK";
}
}  // namespace field
