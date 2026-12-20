#include "pill_position.h"

#include "rounded_bounds.h"
#include "xwayland_display.h"

#include <gdk/gdkx.h>

#include <algorithm>
#include <cmath>
#ifdef HAS_LAYER_SHELL
#include <dlfcn.h>
#include <gtk-layer-shell.h>
#endif

namespace {
constexpr int kPresetMargin = 30;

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
bool MapDesktop(GdkDisplay* display, int* x, int* y) {
  auto* source = gdk_display_get_default();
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

#ifdef HAS_LAYER_SHELL
// Keep layer-shell optional for the AppImage and for X11/GNOME installations.
struct Layer {
  void* library = dlopen("libgtk-layer-shell.so.0", RTLD_LAZY | RTLD_LOCAL);
  template <typename T>
  T Get(const char* name) {
    return library ? reinterpret_cast<T>(dlsym(library, name)) : nullptr;
  }
  decltype(&gtk_layer_is_supported) supported =
      Get<decltype(supported)>("gtk_layer_is_supported");
  decltype(&gtk_layer_init_for_window) init =
      Get<decltype(init)>("gtk_layer_init_for_window");
  decltype(&gtk_layer_set_layer) layer =
      Get<decltype(layer)>("gtk_layer_set_layer");
  decltype(&gtk_layer_set_monitor) monitor =
      Get<decltype(monitor)>("gtk_layer_set_monitor");
  decltype(&gtk_layer_get_monitor) current =
      Get<decltype(current)>("gtk_layer_get_monitor");
  decltype(&gtk_layer_set_anchor) anchor =
      Get<decltype(anchor)>("gtk_layer_set_anchor");
  decltype(&gtk_layer_set_margin) margin =
      Get<decltype(margin)>("gtk_layer_set_margin");
  decltype(&gtk_layer_set_keyboard_mode) keyboard =
      Get<decltype(keyboard)>("gtk_layer_set_keyboard_mode");

  bool Available() const {
    return supported && init && layer && anchor && margin && keyboard &&
           supported();
  }
};
Layer& Shell() {
  static Layer shell;
  return shell;
}
#endif

void RoundCorners(GtkWidget* widget, GtkAllocation* size, gpointer data) {
  auto* window = gtk_widget_get_window(gtk_widget_get_toplevel(widget));
  if (!window) return;
  const auto& reveal = *static_cast<PillReveal*>(data);
  const int x = reveal.InsetX(size->width);
  const int y = reveal.InsetY(pill_layout::kBar);
  auto* region = RoundedBounds(size->width - 2 * x, size->height - 2 * y,
                               PillPosition::kRadius - y);
  cairo_region_translate(region, size->x + x, size->y + y);
  gdk_window_input_shape_combine_region(window, region, 0, 0);
  // XWayland also composites alpha. Its integer X Shape mask would cut
  // through the antialiased edge, particularly at fractional scale.
  auto* screen = gtk_widget_get_screen(widget);
  if (!gdk_screen_is_composited(screen) ||
      gtk_widget_get_visual(widget) != gdk_screen_get_rgba_visual(screen)) {
    gdk_window_shape_combine_region(window, region, 0, 0);
  }
  cairo_region_destroy(region);
}

// Draw the same CSS surface at its current bounds. Keep GTK's children at
// their final allocations so growing the capsule never reflows the content.
gboolean DrawSurface(GtkWidget* widget, cairo_t* cr, gpointer data) {
  const auto& reveal = *static_cast<PillReveal*>(data);
  if (reveal.span == 1.) return FALSE;
  const int width = gtk_widget_get_allocated_width(widget);
  const int height = gtk_widget_get_allocated_height(widget);
  const int x = reveal.InsetX(width);
  const int y = reveal.InsetY(pill_layout::kBar);
  gtk_render_background(gtk_widget_get_style_context(widget), cr, x, y,
                        width - 2 * x, height - 2 * y);
  gtk_container_foreach(GTK_CONTAINER(widget), [](GtkWidget* child, gpointer ctx) {
    gtk_container_propagate_draw(GTK_CONTAINER(gtk_widget_get_parent(child)),
                                 child, static_cast<cairo_t*>(ctx));
  }, cr);
  return TRUE;
}
}  // namespace

PillPosition::PillPosition() {
  display_ = gdk_display_get_default();
  if (!GDK_IS_X11_DISPLAY(display_)) {
#ifdef HAS_LAYER_SHELL
    layered_ = Shell().Available();
#endif
    if (!layered_) display_ = XWaylandDisplay();
  }
  if (!display_) return;
  window_ = gtk_window_new(layered_ ? GTK_WINDOW_TOPLEVEL : GTK_WINDOW_POPUP);
  AttachGrip();
  auto* window = GTK_WINDOW(window_);
  auto* screen = gdk_display_get_default_screen(display_);
  gtk_window_set_screen(window, screen);
  gtk_window_set_decorated(window, FALSE);
  gtk_window_set_resizable(window, FALSE);
  gtk_window_set_accept_focus(window, FALSE);
  gtk_window_set_focus_on_map(window, FALSE);
  gtk_window_set_skip_taskbar_hint(window, TRUE);
  gtk_window_set_skip_pager_hint(window, TRUE);
  gtk_window_set_keep_above(window, TRUE);
  if (auto* rgba = gdk_screen_get_rgba_visual(screen)) {
    gtk_widget_set_visual(window_, rgba);
  }

  if (!layered_) {
    g_signal_connect_after(window_, "map", G_CALLBACK(+[](GtkWidget*, gpointer data) {
      static_cast<PillPosition*>(data)->AlignPopup();
    }), this);
    g_signal_connect_after(window_, "size-allocate",
        G_CALLBACK(+[](GtkWidget*, GtkAllocation*, gpointer data) {
          static_cast<PillPosition*>(data)->AlignPopup();
        }), this);
  }
#ifdef HAS_LAYER_SHELL
  if (layered_) {
    Shell().init(window);
    Shell().layer(window, GTK_LAYER_SHELL_LAYER_OVERLAY);
    Shell().keyboard(window, GTK_LAYER_SHELL_KEYBOARD_MODE_NONE);
    // Leave the output to the compositor until a field supplies a position.
    Shell().anchor(window, GTK_LAYER_SHELL_EDGE_BOTTOM, TRUE);
  }
#endif
}

// The popup reserves space for the preview. Only painted pixels should
// intercept clicks, including while the top edge moves.
void PillPosition::TrackSurface(GtkWidget* surface) {
  g_signal_connect(surface, "size-allocate", G_CALLBACK(RoundCorners), &reveal_);
  g_signal_connect(surface, "draw", G_CALLBACK(DrawSurface), &reveal_);
}

// GTK still routes presses to transparent buttons. Check at press time so a
// gesture begun on an empty part of the opening pill cannot discard a take.
void PillPosition::TrackButton(GtkWidget* button) {
  g_signal_connect(
      button, "button-press-event",
      G_CALLBACK(+[](GtkWidget* w, GdkEventButton*, gpointer) -> gboolean {
        for (; w; w = gtk_widget_get_parent(w))
          if (gtk_widget_get_opacity(w) == 0.) return TRUE;
        return FALSE;
      }), nullptr);
}

void PillPosition::Reveal(GtkWidget* surface, PillReveal frame) {
  const bool reshaping = frame.span != reveal_.span;
  const bool repaint = reshaping || frame.details != reveal_.details ||
                       frame.controls != reveal_.controls;
  if (frame.opacity != reveal_.opacity)
    gtk_widget_set_opacity(surface, frame.opacity);
  reveal_ = frame;
  // The ribbon and labels settle just after the surface does.
  if (repaint) gtk_widget_queue_draw(surface);
  if (!reshaping) return;
  GtkAllocation allocation;
  gtk_widget_get_allocation(surface, &allocation);
  if (allocation.width >= pill_layout::kBar) {
    RoundCorners(surface, &allocation, &reveal_);
  }
}

PillPosition::~PillPosition() {
  if (window_) gtk_widget_destroy(window_);
}

GdkMonitor* PillPosition::FieldMonitor() const {
  if (!field_) return nullptr;
  // Native Wayland windows can report their own origin as (0, 0) on
  // every output. Never treat those offsets as a point on output one.
  if (field_->space == FieldPoint::Space::kWindow) return nullptr;
  const bool pixels = field_->space == FieldPoint::Space::kScreenPixels;
  const int scale = pixels && GDK_IS_X11_DISPLAY(display_)
                        ? gtk_widget_get_scale_factor(window_)
                        : 1;
  int x = static_cast<int>(std::floor(double(field_->x) / scale));
  int y = static_cast<int>(std::floor(double(field_->y) / scale));
  if (!pixels && !MapDesktop(display_, &x, &y)) return nullptr;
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

void PillPosition::Follow(std::optional<FieldPoint> point) {
  const bool changed_focus = !field_ && point;
  field_ = point;
  if (!point || dragging_ || !gtk_widget_get_mapped(window_)) return;
  auto* monitor = FieldMonitor();
  if (!monitor) {
    if (changed_focus) Place(true);
    return;
  }
  const auto previous = area_;
  UseMonitor(monitor, true);
  if (!gdk_rectangle_equal(&area_, &previous)) AlignPopup();
}

void PillPosition::Monitor() {
  auto* monitor = FieldMonitor();
  const bool from_field = monitor != nullptr;
  if (!monitor && layered_) {
    auto* surface = gtk_widget_get_window(window_);
    if (surface) monitor = gdk_display_get_monitor_at_window(display_, surface);
  } else if (!monitor) {
    monitor = FocusMonitor();
  }
  if (!monitor && !layered_) {
    auto* seat = gdk_display_get_default_seat(display_);
    auto* pointer = seat ? gdk_seat_get_pointer(seat) : nullptr;
    if (pointer) {
      gint x = 0, y = 0;
      gdk_device_get_position(pointer, nullptr, &x, &y);
      monitor = gdk_display_get_monitor_at_point(display_, x, y);
    }
  }
  if (!monitor) monitor = gdk_display_get_monitor(display_, 0);
  if (!monitor) return;
  UseMonitor(monitor, from_field);
}

void PillPosition::UseMonitor(GdkMonitor* monitor, bool from_field) {
#ifdef HAS_LAYER_SHELL
  if (layered_ && Shell().monitor) {
    auto* preferred = from_field ? monitor : nullptr;
    auto* window = GTK_WINDOW(window_);
    if (!Shell().current || Shell().current(window) != preferred)
      Shell().monitor(window, preferred);
  }
#else
  (void)from_field;
#endif
  const auto old = area_;
  gdk_monitor_get_workarea(monitor, &area_);
  if (custom_ && old.width) {
    x_ += area_.x - old.x + (area_.width - old.width) / 2;
    y_ += area_.y - old.y + area_.height - old.height;
  }
}

void PillPosition::ApplyPreset(int width, int height) {
  x_ = area_.x + area_.width / 2;
  if (preset_ == "topLeft" || preset_ == "bottomLeft")
    x_ = area_.x + width / 2 + kPresetMargin;
  if (preset_ == "topRight" || preset_ == "bottomRight")
    x_ = area_.x + area_.width - width + width / 2 - kPresetMargin;
  y_ = preset_.rfind("top", 0) == 0 ? area_.y + height + kPresetMargin
                                    : area_.y + area_.height - 36;
}

void PillPosition::Place(bool first) {
  // An idle pill may still be mapped on a previously active output.
  const bool remap = layered_ && first && gtk_widget_get_visible(window_);
  if (remap) gtk_widget_hide(window_);
  if (first || !area_.width || (layered_ && custom_)) Monitor();
  GtkRequisition size{};
  gtk_widget_get_preferred_size(window_, nullptr, &size);
  if (size.width > 0 && size.height > 0) {
    Update(size.width, size.height);
  }
  if (remap) gtk_widget_show(window_);
}

// GTK can reuse the last popup origin after a hidden resize. Re-anchor to
// the allocated size when mapping an idle pill after cancelling a wide one.
void PillPosition::AlignPopup() {
  if (!gtk_widget_get_mapped(window_) || !area_.width) return;
  Update(gtk_widget_get_allocated_width(window_),
         gtk_widget_get_allocated_height(window_));
}

void PillPosition::Update(int width, int height) {
  if (!custom_) ApplyPreset(width, height);
  const int x = area_.x + std::clamp(x_ - area_.x - width / 2, 0,
                                     std::max(0, area_.width - width));
  const int y = area_.y + std::clamp(y_ - area_.y - height, 0,
                                     std::max(0, area_.height - height));
#ifdef HAS_LAYER_SHELL
  if (layered_) {
    return PlaceLayer(x, y, height);
  }
#endif
  if (gtk_widget_get_mapped(window_)) {
    gdk_window_move(gtk_widget_get_window(window_), x, y);
  } else {
    gtk_window_move(GTK_WINDOW(window_), x, y);
  }
}

#ifdef HAS_LAYER_SHELL
void PillPosition::PlaceLayer(int x, int y, int height) {
  auto* window = GTK_WINDOW(window_);
  const bool left = custom_ || preset_ == "topLeft" || preset_ == "bottomLeft";
  const bool right = !custom_ && (preset_ == "topRight" || preset_ == "bottomRight");
  const bool top = !custom_ && preset_.rfind("top", 0) == 0;
  Shell().anchor(window, GTK_LAYER_SHELL_EDGE_LEFT, left);
  Shell().anchor(window, GTK_LAYER_SHELL_EDGE_RIGHT, right);
  Shell().anchor(window, GTK_LAYER_SHELL_EDGE_TOP, top);
  Shell().anchor(window, GTK_LAYER_SHELL_EDGE_BOTTOM, !top);
  Shell().margin(window, GTK_LAYER_SHELL_EDGE_LEFT, left ? x - area_.x : 0);
  Shell().margin(window, GTK_LAYER_SHELL_EDGE_RIGHT, right ? kPresetMargin : 0);
  Shell().margin(window, GTK_LAYER_SHELL_EDGE_TOP, top ? kPresetMargin : 0);
  const int bottom = custom_ ? area_.height + area_.y - y - height : 36;
  Shell().margin(window, GTK_LAYER_SHELL_EDGE_BOTTOM, top ? 0 : bottom);
}
#endif

void PillPosition::SetPreset(const std::string& preset) {
  if (preset_ == preset) return;
  preset_ = preset;
  Reset();
}

void PillPosition::Reset() {
  custom_ = false;
  if (window_ && gtk_widget_get_visible(window_)) Place(true);
}

void PillPosition::AttachGrip() {
  gtk_widget_add_events(window_, GDK_BUTTON_PRESS_MASK |
                                     GDK_BUTTON_RELEASE_MASK |
                                     GDK_BUTTON1_MOTION_MASK);
  g_signal_connect(window_, "unmap", G_CALLBACK(+[](GtkWidget*, gpointer data) {
    static_cast<PillPosition*>(data)->dragging_ = false;
  }), this);
  g_signal_connect(window_, "button-press-event", G_CALLBACK(Press), this);
  g_signal_connect(window_, "motion-notify-event", G_CALLBACK(Drag), this);
  g_signal_connect(
      window_, "button-release-event",
      G_CALLBACK(+[](GtkWidget*, GdkEventButton* event, gpointer data) {
        if (event->button == GDK_BUTTON_PRIMARY)
          static_cast<PillPosition*>(data)->dragging_ = false;
        return FALSE;
      }), this);
  g_signal_connect(
      window_, "realize", G_CALLBACK(+[](GtkWidget* widget, gpointer) {
        g_autoptr(GdkCursor) cursor =
            gdk_cursor_new_from_name(gtk_widget_get_display(widget), "grab");
        gdk_window_set_cursor(gtk_widget_get_window(widget), cursor);
      }),
      nullptr);
}

gboolean PillPosition::Press(GtkWidget*, GdkEventButton* event, gpointer data) {
  if (event->button != GDK_BUTTON_PRIMARY) return FALSE;
  auto* self = static_cast<PillPosition*>(data);
  // GTK bubbles events from child windows, including button glyphs.
  auto* target = gtk_get_event_widget(reinterpret_cast<GdkEvent*>(event));
  self->dragging_ = target && !gtk_widget_get_ancestor(target, GTK_TYPE_BUTTON);
  if (!self->dragging_) return FALSE;
  if (self->layered_) {
    self->Monitor();
    if (!self->custom_) {
      self->ApplyPreset(gtk_widget_get_allocated_width(self->window_),
                        gtk_widget_get_allocated_height(self->window_));
    }
  }
  self->grab_x_ = event->x_root - (self->layered_ ? 0 : self->x_);
  self->grab_y_ = event->y_root - (self->layered_ ? 0 : self->y_);
  return TRUE;
}

gboolean PillPosition::Drag(GtkWidget*, GdkEventMotion* event, gpointer data) {
  if (!(event->state & GDK_BUTTON1_MASK)) return FALSE;
  auto* self = static_cast<PillPosition*>(data);
  if (!self->dragging_) return FALSE;
  self->custom_ = true;
  self->x_ = (self->layered_ ? self->x_ : 0) + event->x_root - self->grab_x_;
  self->y_ = (self->layered_ ? self->y_ : 0) + event->y_root - self->grab_y_;
  self->Place(false);
  return TRUE;
}
