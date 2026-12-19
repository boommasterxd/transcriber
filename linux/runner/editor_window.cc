#include "editor_window.h"

G_DEFINE_AUTOPTR_CLEANUP_FUNC(AtspiAccessible, g_object_unref)
G_DEFINE_AUTOPTR_CLEANUP_FUNC(AtspiStateSet, g_object_unref)

namespace field {
namespace {
constexpr int kMaxApps = 128;
constexpr int kMaxWindows = 256;

// Qt can expose an active top-level widget as a filler instead of a frame.
bool CheckWindows(AtspiAccessible* app, gint64 deadline, int* remaining,
                  AtspiAccessible** active) {
  const int count = atspi_accessible_get_child_count(app, nullptr);
  if (count < 0 || count > *remaining) return false;
  *remaining -= count;
  for (int i = 0; i < count; ++i) {
    if (g_get_monotonic_time() >= deadline) return false;
    g_autoptr(AtspiAccessible) candidate =
        atspi_accessible_get_child_at_index(app, i, nullptr);
    if (!ActiveWindow(candidate)) continue;
    if (*active) return false;
    *active = g_steal_pointer(&candidate);
  }
  return true;
}
}  // namespace

std::string Toolkit(AtspiAccessible* object) {
  g_autoptr(AtspiAccessible) app =
      atspi_accessible_get_application(object, nullptr);
  if (!app) return {};
  g_autofree char* toolkit = atspi_accessible_get_toolkit_name(app, nullptr);
  return toolkit ? toolkit : "";
}

bool HasState(AtspiAccessible* object, AtspiStateType state) {
  atspi_accessible_clear_cache_single(object);
  g_autoptr(AtspiStateSet) states = atspi_accessible_get_state_set(object);
  return states && atspi_state_set_contains(states, state) &&
         !atspi_state_set_contains(states, ATSPI_STATE_DEFUNCT) &&
         !atspi_state_set_contains(states, ATSPI_STATE_ICONIFIED);
}

bool HasNativeFocus(AtspiAccessible* current) {
  // On first use Chromium can send only a web caret event while the native
  // address bar owns keyboard input. Always check the frame's focused controls.
  if (!current || !HasState(current, ATSPI_STATE_FOCUSED)) return false;
  const auto toolkit = Toolkit(current);
  return !toolkit.empty() && toolkit != "Chromium" &&
         atspi_accessible_get_role(current, nullptr) != ATSPI_ROLE_DOCUMENT_WEB;
}

bool ActiveWindow(AtspiAccessible* window) {
  return window && HasState(window, ATSPI_STATE_ACTIVE);
}

// An activation event normally supplies this directly. When joining late,
// consider only the desktop's applications and their immediate windows.
AtspiAccessible* FindWindow(gint64 deadline) {
  g_autoptr(AtspiAccessible) desktop = atspi_get_desktop(0);
  if (!desktop) return nullptr;
  const int count = atspi_accessible_get_child_count(desktop, nullptr);
  if (count < 1 || count > kMaxApps) return nullptr;
  g_autoptr(AtspiAccessible) active = nullptr;
  int remaining = kMaxWindows;
  for (int i = 0; i < count; ++i) {
    if (g_get_monotonic_time() >= deadline) return nullptr;
    g_autoptr(AtspiAccessible) app =
        atspi_accessible_get_child_at_index(desktop, i, nullptr);
    if (app && !CheckWindows(app, deadline, &remaining, &active))
      return nullptr;
  }
  return g_steal_pointer(&active);
}
}  // namespace field
