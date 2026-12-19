#pragma once

#include <gdk/gdkx.h>

// Share one secondary connection for the popup and, on desktops omitting
// the initial portal offer, the list of clipboard formats. Never take focus.
inline GdkDisplay* XWaylandDisplay() {
  const char* name = g_getenv("DISPLAY");
  if (!name || !*name) return nullptr;
  static GdkDisplay* secondary = gdk_display_open(name);
  return secondary && GDK_IS_X11_DISPLAY(secondary) ? secondary : nullptr;
}
