#pragma once

#include <gdk/gdkwayland.h>

inline bool IsDesktop(const char* name) {
  const char* desktop = g_getenv("XDG_CURRENT_DESKTOP");
  if (!desktop) return false;
  g_auto(GStrv) names = g_strsplit(desktop, ":", -1);
  return g_strv_contains(names, name);
}

inline bool IsKdeWayland() {
  return GDK_IS_WAYLAND_DISPLAY(gdk_display_get_default()) && IsDesktop("KDE");
}
