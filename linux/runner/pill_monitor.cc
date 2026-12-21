#include "pill_position.h"

#include "wayland_desktop.h"
#include "xwayland_display.h"

#include <cmath>
#include <memory>

namespace {
GdkRectangle DesktopBounds(GdkDisplay* display) {
  GdkRectangle bounds{};
  const int count = gdk_display_get_n_monitors(display);
  for (int i = 0; i < count; ++i) {
    GdkRectangle rect{};
    gdk_monitor_get_geometry(gdk_display_get_monitor(display, i), &rect);
    if (i == 0)
      bounds = rect;
    else
      gdk_rectangle_union(&bounds, &rect, &bounds);
  }
  return bounds;
}

// GNOME can give XWayland a uniformly enlarged desktop when just one
// Wayland output is scaled. The popup's GTK scale alone misses that change.
bool MapDesktop(GdkDisplay* source, GdkDisplay* display, int* x, int* y) {
  if (source == display) return true;
  const auto from = DesktopBounds(source);
  const auto to = DesktopBounds(display);
  if (from.width <= 0 || from.height <= 0 || to.width <= 0 || to.height <= 0)
    return false;
  const double dx = double(*x) - from.x;
  const double dy = double(*y) - from.y;
  if (dx < 0 || dy < 0 || dx >= from.width || dy >= from.height) return false;
  const double sx = double(to.width) / from.width;
  const double sy = double(to.height) / from.height;
  if (std::abs(sx - sy) > .01) return false;
  *x = to.x + static_cast<int>(std::floor(dx * sx));
  *y = to.y + static_cast<int>(std::floor(dy * sy));
  return true;
}

// GTK 3 on Wayland exposes the model, not the connector. XWayland
// advertises KWin's output names. Match by name, never by enumeration order.
GdkMonitor* NamedMonitor(GdkDisplay* display, const std::string& name) {
  if (name.empty()) return nullptr;
  auto* x11 = XWaylandDisplay();
  if (!x11 || !GDK_IS_X11_DISPLAY(x11)) return nullptr;
  const int count = gdk_display_get_n_monitors(x11);
  for (int i = 0; i < count; ++i) {
    auto* monitor = gdk_display_get_monitor(x11, i);
    if (g_strcmp0(gdk_monitor_get_model(monitor), name.c_str())) continue;
    if (display == x11) return monitor;
    GdkRectangle area{};
    gdk_monitor_get_geometry(monitor, &area);
    int x = area.x + area.width / 2;
    int y = area.y + area.height / 2;
    if (!MapDesktop(x11, display, &x, &y)) return nullptr;
    return gdk_display_get_monitor_at_point(display, x, y);
  }
  return nullptr;
}
}  // namespace

void PillPosition::ClearOutput() {
  output_.clear();
  if (query_) query_->owner = nullptr;
  query_ = nullptr;
}

void PillPosition::QueryOutput() {
  // Piggyback on the verified field's location updates. A delayed or
  // unsupported compositor must never block focus checks or insertion.
  if (query_ || !IsKdeWayland()) return;
  auto* application = g_application_get_default();
  if (!application || !g_application_get_is_registered(application)) return;
  auto* bus = g_application_get_dbus_connection(application);
  if (!bus) return;
  query_ = new OutputQuery{this};
  g_dbus_connection_call(
      bus, "org.kde.KWin", "/KWin", "org.kde.KWin", "activeOutputName",
      nullptr, G_VARIANT_TYPE("(s)"), G_DBUS_CALL_FLAGS_NO_AUTO_START, 150,
      nullptr,
      [](GObject* bus, GAsyncResult* result, gpointer data) {
        std::unique_ptr<OutputQuery> request(static_cast<OutputQuery*>(data));
        g_autoptr(GVariant) value = g_dbus_connection_call_finish(
            G_DBUS_CONNECTION(bus), result, nullptr);
        auto* self = request->owner;
        if (!self) return;
        self->query_ = nullptr;
        if (!value) return;
        const char* name = nullptr;
        g_variant_get(value, "(&s)", &name);
        if (!*name || self->output_ == name) return;
        self->output_ = name;
        self->FollowMonitor(false);
      },
      query_);
}

GdkMonitor* PillPosition::FieldMonitor() const {
  if (!field_) return nullptr;
  // Native Wayland windows can report their own origin as (0, 0) on
  // every output. Never treat those offsets as a point on output one.
  if (field_->space == FieldPoint::Space::kWindow)
    return NamedMonitor(display_, output_);
  const bool pixels = field_->space == FieldPoint::Space::kScreenPixels;
  const int scale = pixels && GDK_IS_X11_DISPLAY(display_)
                        ? gtk_widget_get_scale_factor(window_)
                        : 1;
  int x = static_cast<int>(std::floor(double(field_->x) / scale));
  int y = static_cast<int>(std::floor(double(field_->y) / scale));
  if (!pixels && !MapDesktop(gdk_display_get_default(), display_, &x, &y)) return nullptr;
  auto* monitor = gdk_display_get_monitor_at_point(display_, x, y);
  if (!monitor) return nullptr;
  // GDK also returns the nearest monitor for points in a gap or off screen.
  GdkRectangle bounds{};
  gdk_monitor_get_geometry(monitor, &bounds);
  return x >= bounds.x && x < bounds.x + bounds.width && y >= bounds.y &&
                 y < bounds.y + bounds.height
             ? monitor
             : nullptr;
}

GdkMonitor* PillPosition::FocusMonitor() const {
  ::Window id = 0;
  int revert = 0;
  XGetInputFocus(GDK_DISPLAY_XDISPLAY(display_), &id, &revert);
  if (id == None || id == PointerRoot) return nullptr;
  auto* active = gdk_x11_window_foreign_new_for_display(display_, id);
  if (!active) return nullptr;
  auto* monitor = gdk_display_get_monitor_at_window(display_, active);
  g_object_unref(active);
  return monitor;
}
