#pragma once

#include <gdk/gdkx.h>
#include <X11/extensions/XI2.h>

namespace xwayland {
// GTK 3 can look up an X atom on the default Wayland display when a portal
// keyboard disappears. The auxiliary popup needs no tablet tool metadata.
// Leave button, motion, keyboard and device hotplug events untouched.
inline GdkFilterReturn FilterProperties(GdkXEvent* raw, GdkEvent*, gpointer data) {
  const auto* event = static_cast<XEvent*>(raw);
  if (event->type != GenericEvent || event->xcookie.display != data ||
      event->xcookie.evtype != XI_PropertyEvent)
    return GDK_FILTER_CONTINUE;
  static const int input = [](Display* display) {
    int opcode = 0, first = 0, error = 0;
    return XQueryExtension(display, "XInputExtension", &opcode, &first, &error)
               ? opcode
               : -1;
  }(event->xcookie.display);
  return event->xcookie.extension == input ? GDK_FILTER_REMOVE
                                           : GDK_FILTER_CONTINUE;
}

inline GdkDisplay* Open(const char* name) {
  auto* display = gdk_display_open(name);
  if (!display || !GDK_IS_X11_DISPLAY(display)) return nullptr;
  if (!GDK_IS_X11_DISPLAY(gdk_display_get_default()))
    gdk_window_add_filter(nullptr, FilterProperties, GDK_DISPLAY_XDISPLAY(display));
  return display;
}
}  // namespace xwayland

// Share one secondary connection for the popup, X11 frame attribution and
// clipboard formats when the portal omits its initial offer. Never take focus.
inline GdkDisplay* XWaylandDisplay() {
  const char* name = g_getenv("DISPLAY");
  if (!name || !*name) return nullptr;
  static GdkDisplay* secondary = xwayland::Open(name);
  return secondary;
}
