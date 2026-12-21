#include "editor_window.h"

#include <gdk/gdkwayland.h>

#include <cmath>
#include <cstdlib>
#include <string_view>

G_DEFINE_AUTOPTR_CLEANUP_FUNC(AtspiAccessible, g_object_unref)
G_DEFINE_AUTOPTR_CLEANUP_FUNC(AtspiComponent, g_object_unref)
G_DEFINE_AUTOPTR_CLEANUP_FUNC(AtspiStateSet, g_object_unref)

namespace field {
namespace {
constexpr int kMaxApps = 128;
constexpr int kMaxWindows = 256;

std::optional<AtspiRect> Bounds(
    AtspiAccessible* object, AtspiCoordType coords = ATSPI_COORD_TYPE_SCREEN) {
  if (!object) return {};
  g_autoptr(AtspiComponent) component =
      atspi_accessible_get_component_iface(object);
  if (!component) return {};
  auto* bounds = atspi_component_get_extents(component, coords, nullptr);
  if (!bounds) return {};
  const auto rect = *bounds;
  g_boxed_free(ATSPI_TYPE_RECT, bounds);
  if (rect.width <= 0 || rect.height <= 0 || rect.x == G_MININT ||
      rect.y == G_MININT || rect.x > G_MAXINT - rect.width ||
      rect.y > G_MAXINT - rect.height)
    return {};
  return rect;
}

// GNOME's Clutter stage stays active and focused even when another process
// owns the keyboard. Ignore only the Shell's stage, never a second app.
bool ShellStage(AtspiAccessible* window) {
  if (atspi_accessible_get_role(window, nullptr) != ATSPI_ROLE_WINDOW ||
      Toolkit(window) != "clutter" || !HasState(window, ATSPI_STATE_FOCUSED))
    return false;
  g_autoptr(GDBusConnection) bus =
      g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  if (!bus) return false;
  g_autoptr(GVariant) result = g_dbus_connection_call_sync(
      bus, "org.freedesktop.DBus", "/org/freedesktop/DBus",
      "org.freedesktop.DBus", "GetConnectionUnixProcessID",
      g_variant_new("(s)", "org.gnome.Shell"), G_VARIANT_TYPE("(u)"),
      G_DBUS_CALL_FLAGS_NO_AUTO_START, 10, nullptr, nullptr);
  if (!result) return false;
  guint32 pid = 0;
  g_variant_get(result, "(u)", &pid);
  return pid && pid == atspi_accessible_get_process_id(window, nullptr);
}

// Only inspect the Shell's accessibility tree. Its first panel contains
// the window stack. A different hierarchy simply leaves placement to GDK.
AtspiAccessible* WindowStack(gint64 deadline) {
  const char* session = g_getenv("XDG_CURRENT_DESKTOP");
  if (session && std::string_view(session).find("GNOME") == std::string_view::npos)
    return nullptr;
  g_autoptr(AtspiAccessible) desktop = atspi_get_desktop(0);
  if (!desktop) return nullptr;
  const int count = atspi_accessible_get_child_count(desktop, nullptr);
  if (count < 1 || count > kMaxApps) return nullptr;
  // Only remember an index, never a window. Recheck its owner every time.
  static int hint = 0;
  for (int i = 0; i < count; ++i) {
    if (g_get_monotonic_time() >= deadline) break;
    const int index = (hint + i) % count;
    g_autoptr(AtspiAccessible) app =
        atspi_accessible_get_child_at_index(desktop, index, nullptr);
    if (!app || Toolkit(app) != "clutter") continue;
    g_autoptr(AtspiAccessible) stage =
        atspi_accessible_get_child_at_index(app, 0, nullptr);
    if (!stage || !ShellStage(stage)) continue;
    g_autoptr(AtspiAccessible) root =
        atspi_accessible_get_child_at_index(stage, 0, nullptr);
    if (!root || atspi_accessible_get_role(root, nullptr) != ATSPI_ROLE_PANEL)
      break;
    hint = index;
    return atspi_accessible_get_child_at_index(root, 0, nullptr);
  }
  return nullptr;
}

struct FramePoint {
  int x;
  int y;
  double page_scale = 1;
};

// Chromium describes the web document and its controls in device pixels,
// but its enclosing native view and toolbar in window units. Use the same
// viewport on both sides of that boundary, including for nested frames.
FramePoint BrowserPoint(AtspiAccessible* object, AtspiAccessible* frame,
                        FramePoint point) {
  g_autoptr(AtspiAccessible) page =
      PageOf(frame, object, g_get_monotonic_time() + 12000);
  if (!page) return point;
  g_autoptr(AtspiAccessible) parent =
      atspi_accessible_get_parent(page, nullptr);
  const auto document = Bounds(page);
  const auto view = Bounds(parent);
  if (!view || !document) return point;
  const double scale = double(document->width) / view->width;
  if (scale < .5 || scale > 8 ||
      std::abs(document->height - scale * view->height) > 2)
    return point;
  const double x = view->x + (double(point.x) - document->x) / scale;
  const double y = view->y + (double(point.y) - document->y) / scale;
  if (x < G_MININT || x > G_MAXINT || y < G_MININT || y > G_MAXINT)
    return point;
  return {int(std::floor(x)), int(std::floor(y)), scale};
}

std::optional<FieldPoint> SurfacePoint(const AtspiRect& bounds,
                                       const AtspiRect& frame,
                                       FramePoint point, bool gtk) {
  const int dx = bounds.width - frame.width;
  const int dy = bounds.height - frame.height;
  const bool shadow = gtk && dx >= 0 && dy >= 0 && dx <= 64 && dy <= 64 &&
                      std::abs(dx - dy) <= 2;
  constexpr auto space = FieldPoint::Space::kLogicalScreen;
  if ((!dx && !dy) || shadow)
    return FieldPoint{bounds.x + dx / 2 + point.x,
                      bounds.y + dy / 2 + point.y, space};
  // A browser-specific UI scale can also apply to the entire window.
  // Accept that relation only when independently measured at the page.
  const double scale = point.page_scale;
  if (scale == 1 || std::abs(bounds.width - frame.width * scale) > 2 ||
      std::abs(bounds.height - frame.height * scale) > 2)
    return {};
  const int x = int(double(point.x) * bounds.width / frame.width);
  const int y = int(double(point.y) * bounds.height / frame.height);
  return FieldPoint{bounds.x + x, bounds.y + y, space};
}

// Native Wayland apps often give AT-SPI window-relative coordinates.
// Match visible surfaces front to back. GTK 4 excludes its client-side
// shadow from the frame, while Shell includes it on all four sides.
// No title, text, or other application content is needed for placement.
std::optional<FieldPoint> ScreenPoint(const AtspiRect& frame, FramePoint point,
                                      bool gtk) {
  const auto deadline = g_get_monotonic_time() + 12000;
  g_autoptr(AtspiAccessible) stack = WindowStack(deadline);
  if (!stack || !HasState(stack, ATSPI_STATE_SHOWING)) return {};
  const int count = atspi_accessible_get_child_count(stack, nullptr);
  if (count < 2 || count > kMaxWindows) return {};
  // The bottom child holds the desktop background.
  for (int i = count - 1; i > 0; --i) {
    if (g_get_monotonic_time() >= deadline) break;
    g_autoptr(AtspiAccessible) surface =
        atspi_accessible_get_child_at_index(stack, i, nullptr);
    if (!surface || !HasState(surface, ATSPI_STATE_SHOWING)) continue;
    const auto bounds = Bounds(surface);
    if (!bounds) continue;
    if (auto match = SurfacePoint(*bounds, frame, point, gtk)) return match;
  }
  return {};
}

// Qt can expose an active top-level widget as a filler instead of a frame.
bool CheckWindows(AtspiAccessible* app, gint64 deadline, int* remaining,
                  GPtrArray* active) {
  const int count = atspi_accessible_get_child_count(app, nullptr);
  if (count < 0 || count > *remaining) return false;
  *remaining -= count;
  for (int i = 0; i < count; ++i) {
    if (g_get_monotonic_time() >= deadline) return false;
    g_autoptr(AtspiAccessible) candidate =
        atspi_accessible_get_child_at_index(app, i, nullptr);
    if (!ActiveWindow(candidate)) continue;
    if (active->len >= 2) return false;
    g_ptr_array_add(active, g_steal_pointer(&candidate));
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
  // Shell may announce its stage after the client during an Alt+Tab. Apply
  // the same exclusion to cached activation events and fresh discovery.
  return window && HasState(window, ATSPI_STATE_ACTIVE) && !ShellStage(window);
}

AtspiAccessible* PageOf(AtspiAccessible* frame, AtspiAccessible* field,
                        gint64 deadline) {
  if (!frame || !field ||
      ATSPI_OBJECT(field)->app != ATSPI_OBJECT(frame)->app ||
      !HasState(field, ATSPI_STATE_FOCUSED))
    return nullptr;
  g_autoptr(AtspiAccessible) page = nullptr;
  g_autoptr(AtspiAccessible) node = atspi_accessible_get_parent(field, nullptr);
  for (int i = 0; node && i < 48 && g_get_monotonic_time() < deadline; ++i) {
    if (node == frame) return g_steal_pointer(&page);
    if (atspi_accessible_get_role(node, nullptr) == ATSPI_ROLE_DOCUMENT_WEB)
      g_set_object(&page, node);
    auto* parent = atspi_accessible_get_parent(node, nullptr);
    g_object_unref(node);
    node = parent;
  }
  return nullptr;
}

std::optional<FieldPoint> Center(AtspiAccessible* object, AtspiAccessible* frame) {
  const auto window = Bounds(frame);
  const bool local = GDK_IS_WAYLAND_DISPLAY(gdk_display_get_default()) &&
                     (!window || (!window->x && !window->y));
  // GTK 4 reports (0, 0) for every child in screen coordinates on Wayland.
  const auto toolkit = local ? Toolkit(object) : std::string();
  const bool gtk = toolkit == "GTK";
  const auto field = Bounds(object, gtk ? ATSPI_COORD_TYPE_WINDOW
                                        : ATSPI_COORD_TYPE_SCREEN);
  if (!field) return {};
  FramePoint center{field->x + field->width / 2, field->y + field->height / 2};
  if (window && toolkit == "Chromium")
    center = BrowserPoint(object, frame, center);
  if (window && (center.x < window->x || center.x >= window->x + window->width ||
                 center.y < window->y || center.y >= window->y + window->height))
    return {};
  if (!local)
    return FieldPoint{center.x, center.y, FieldPoint::Space::kScreenPixels};
  if (window) {
    if (auto point = ScreenPoint(*window, center, gtk)) return point;
  }
  return FieldPoint{center.x, center.y, FieldPoint::Space::kWindow};
}

// An activation event normally supplies this directly. When joining late,
// consider only the desktop's applications and their immediate windows.
AtspiAccessible* FindWindow(gint64 deadline) {
  g_autoptr(AtspiAccessible) desktop = atspi_get_desktop(0);
  if (!desktop) return nullptr;
  const int count = atspi_accessible_get_child_count(desktop, nullptr);
  if (count < 1 || count > kMaxApps) return nullptr;
  g_autoptr(GPtrArray) active = g_ptr_array_new_with_free_func(g_object_unref);
  int remaining = kMaxWindows;
  for (int i = 0; i < count; ++i) {
    if (g_get_monotonic_time() >= deadline) return nullptr;
    g_autoptr(AtspiAccessible) app =
        atspi_accessible_get_child_at_index(desktop, i, nullptr);
    if (app && !CheckWindows(app, deadline, &remaining, active))
      return nullptr;
  }
  if (!active->len) return nullptr;
  auto* first = ATSPI_ACCESSIBLE(active->pdata[0]);
  if (active->len == 1) return ATSPI_ACCESSIBLE(g_object_ref(first));
  auto* second = ATSPI_ACCESSIBLE(active->pdata[1]);
  if (DecorationOf(first, second)) return ATSPI_ACCESSIBLE(g_object_ref(second));
  if (DecorationOf(second, first)) return ATSPI_ACCESSIBLE(g_object_ref(first));
  return nullptr;
}
}  // namespace field
