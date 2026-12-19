#include "window_frame.h"

#include <gdk/gdkx.h>
#undef Success

#include "channel_values.h"
#include "rounded_bounds.h"

namespace {
FlValue* ReducedMotion(GtkSettings* settings) {
  gboolean enabled = TRUE;
  g_object_get(settings, "gtk-enable-animations", &enabled, nullptr);
  return fl_value_new_bool(!enabled);
}

char* FrameColor(FlValue* arguments, const char* key) {
  if (!arguments) return g_strdup("transparent");
  const auto argb = static_cast<unsigned>(Number(arguments, key));
  return g_strdup_printf("#%06x", argb & 0xffffff);
}

constexpr int kSquareStates =
    GDK_WINDOW_STATE_MAXIMIZED | GDK_WINDOW_STATE_FULLSCREEN |
    GDK_WINDOW_STATE_TILED | GDK_WINDOW_STATE_TOP_TILED |
    GDK_WINDOW_STATE_RIGHT_TILED | GDK_WINDOW_STATE_BOTTOM_TILED |
    GDK_WINDOW_STATE_LEFT_TILED;

bool SquareCorners(GdkWindow* window) {
  return window && (gdk_window_get_state(window) & kSquareStates);
}

void ShapeSolidFrame(GtkWidget* widget, GtkAllocation* size, gpointer) {
  // X11 window managers without GTK frame extents draw an opaque resize
  // grip outside the Flutter view, even when a compositor is present.
  auto* context = gtk_widget_get_style_context(widget);
  if (!gtk_style_context_has_class(context, "solid-csd")) return;
  auto* window = gtk_widget_get_window(widget);
  if (!window) return;
  if (SquareCorners(window)) {
    gdk_window_shape_combine_region(window, nullptr, 0, 0);
    return;
  }
  auto* bounds = RoundedBounds(size->width, size->height, 22);
  gdk_window_shape_combine_region(window, bounds, 0, 0);
  cairo_region_destroy(bounds);
}
}  // namespace

WindowFrame::WindowFrame(GtkWindow* window, FlEngine* engine)
    : window_(window),
      buttons_(gtk_gesture_multi_press_new(GTK_WIDGET(window))) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  channel_ = fl_method_channel_new(fl_engine_get_binary_messenger(engine),
                                   "app/window", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      channel_,
      [](FlMethodChannel*, FlMethodCall* call, gpointer data) {
        static_cast<WindowFrame*>(data)->Call(call);
      },
      this, nullptr);

  motion_handler_ = g_signal_connect(
      gtk_widget_get_settings(GTK_WIDGET(window_)), "notify::gtk-enable-animations",
      G_CALLBACK(+[](GtkSettings* settings, GParamSpec*, gpointer data) {
        g_autoptr(FlValue) state = ReducedMotion(settings);
        fl_method_channel_invoke_method(FL_METHOD_CHANNEL(data), "reducedMotion",
                                        state, nullptr, nullptr, nullptr);
      }),
      channel_);

  // Reserve the shadow and grip before Flutter supplies the palette.
  SetBorder(nullptr);
  gtk_style_context_add_provider_for_screen(
      gtk_widget_get_screen(GTK_WIDGET(window_)), GTK_STYLE_PROVIDER(border_),
      GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
  state_handler_ = g_signal_connect(
      window_, "window-state-event",
      G_CALLBACK(+[](GtkWidget*, GdkEventWindowState* event, gpointer data) {
        if (event->changed_mask & kSquareStates)
          static_cast<WindowFrame*>(data)->Changed(event->new_window_state);
        return FALSE;
      }),
      this);
  if (GDK_IS_X11_DISPLAY(gtk_widget_get_display(GTK_WIDGET(window_)))) {
    g_signal_connect_after(window_, "size-allocate", G_CALLBACK(ShapeSolidFrame),
                           nullptr);
  }

  // Dart recognizes the drag after a small motion. Wayland needs the
  // originating device and button event for the compositor's grab.
  gtk_event_controller_set_propagation_phase(GTK_EVENT_CONTROLLER(buttons_),
                                             GTK_PHASE_CAPTURE);
  gtk_gesture_single_set_button(GTK_GESTURE_SINGLE(buttons_), 0);
  g_signal_connect(buttons_, "pressed",
                   G_CALLBACK(+[](GtkGestureMultiPress*, gint, gdouble, gdouble,
                                  gpointer data) {
                     static_cast<WindowFrame*>(data)->RememberPress();
                   }),
                   this);
}

WindowFrame::~WindowFrame() {
  g_signal_handler_disconnect(gtk_widget_get_settings(GTK_WIDGET(window_)),
                              motion_handler_);
  g_signal_handler_disconnect(window_, state_handler_);
  g_clear_pointer(&press_, gdk_event_free);
  gtk_style_context_remove_provider_for_screen(
      gtk_widget_get_screen(GTK_WIDGET(window_)), GTK_STYLE_PROVIDER(border_));
  g_clear_object(&border_);
  g_clear_object(&buttons_);
  fl_method_channel_set_method_call_handler(channel_, nullptr, nullptr,
                                            nullptr);
  g_clear_object(&channel_);
}

void WindowFrame::SyncCorners() {
  auto* widget = GTK_WIDGET(window_);
  auto* surface = gtk_widget_get_window(widget);
  const bool square = SquareCorners(surface);
  auto* style = gtk_widget_get_style_context(widget);
  if (square)
    gtk_style_context_add_class(style, "square-frame");
  else
    gtk_style_context_remove_class(style, "square-frame");
  if (surface && GDK_IS_X11_WINDOW(surface)) {
    GtkAllocation size;
    gtk_widget_get_allocation(widget, &size);
    ShapeSolidFrame(widget, &size, nullptr);
  }
  g_autoptr(FlValue) value = fl_value_new_bool(square);
  fl_method_channel_invoke_method(channel_, "squareCorners", value, nullptr,
                                  nullptr, nullptr);
}

void WindowFrame::Changed(GdkWindowState flags) {
  SyncCorners();
  g_autoptr(FlValue) state =
      fl_value_new_bool((flags & GDK_WINDOW_STATE_MAXIMIZED) != 0);
  fl_method_channel_invoke_method(channel_, "maximized", state, nullptr,
                                  nullptr, nullptr);
}

void WindowFrame::RememberPress() {
  g_clear_pointer(&press_, gdk_event_free);
  auto* sequence =
      gtk_gesture_single_get_current_sequence(GTK_GESTURE_SINGLE(buttons_));
  const auto* event = gtk_gesture_get_last_event(buttons_, sequence);
  if (event) press_ = gdk_event_copy(event);
}

void WindowFrame::EndHover() {
  // When remapping a Wayland window, GTK can replay the pointer's position
  // at close. End that stale hover after activation. The next real movement
  // supplies the current position.
  if (!press_ || press_->type != GDK_BUTTON_PRESS) return;
  auto* target = gtk_get_event_widget(press_);
  if (!target || gtk_widget_get_toplevel(target) != GTK_WIDGET(window_)) return;
  auto* device = gdk_event_get_device(press_);
  if (!device || gdk_device_get_source(device) != GDK_SOURCE_MOUSE) return;
  g_autoptr(GdkEvent) leave = gdk_event_new(GDK_LEAVE_NOTIFY);
  leave->crossing.window = GDK_WINDOW(g_object_ref(press_->any.window));
  leave->crossing.x = press_->button.x;
  leave->crossing.y = press_->button.y;
  leave->crossing.mode = GDK_CROSSING_NORMAL;
  leave->crossing.detail = GDK_NOTIFY_NONLINEAR;
  leave->crossing.time = gtk_get_current_event_time();
  gdk_event_set_device(leave, device);
  gtk_widget_event(target, leave);
  g_clear_pointer(&press_, gdk_event_free);
}

void WindowFrame::Drag() {
  if (!press_) return;
  auto* device = gdk_event_get_device(press_);
  gdouble x = 0, y = 0;
  if (!device || !gdk_event_get_root_coords(press_, &x, &y)) return;
  auto* surface = gtk_widget_get_window(GTK_WIDGET(window_));
  gdk_window_begin_move_drag_for_device(
      surface, device, GDK_BUTTON_PRIMARY, static_cast<int>(x),
      static_cast<int>(y), gdk_event_get_time(press_));
  g_clear_pointer(&press_, gdk_event_free);
}

void WindowFrame::SetBorder(FlValue* arguments) {
  // Keep the outline outside the Flutter view and inside the existing
  // resize grip. A solid X11 grip adds 4px to the 18px corner radius.
  g_autofree char* background = FrameColor(arguments, "background");
  g_autofree char* outline = FrameColor(arguments, "outline");
  g_autofree char* rules = g_strdup_printf(
      "window#transcriber-main { background: transparent; }"
      "#transcriber-main decoration { border: none; border-radius: 18px;"
      " background: transparent; box-shadow: 0 6px 25px rgba(0,0,0,0.28),"
      " 0 0 0 1px %s; }"
      "#transcriber-main.solid-csd decoration { margin: 0; padding: 4px;"
      " border-radius: 22px; background-color: %s;"
      " box-shadow: inset 0 0 0 1px %s; }"
      "#transcriber-main.square-frame decoration { border-radius: 0;"
      " box-shadow: none; }",
      outline, background, outline);
  gtk_css_provider_load_from_data(border_, rules, -1, nullptr);
}

void WindowFrame::Call(FlMethodCall* call) {
  const char* method = fl_method_call_get_name(call);
  if (g_str_equal(method, "reducedMotion")) {
    g_autoptr(FlValue) state =
        ReducedMotion(gtk_widget_get_settings(GTK_WIDGET(window_)));
    return Success(call, state);
  }
  if (g_str_equal(method, "configure")) {
    SetBorder(fl_method_call_get_args(call));
    SyncCorners();
    g_autoptr(FlValue) state =
        fl_value_new_bool(gtk_window_is_maximized(window_));
    return Success(call, state);
  }
  if (g_str_equal(method, "drag")) {
    Drag();
  } else if (g_str_equal(method, "menu")) {
    if (press_)
      gdk_window_show_window_menu(gtk_widget_get_window(GTK_WIDGET(window_)),
                                  press_);
  } else if (g_str_equal(method, "minimize")) {
    gtk_window_iconify(window_);
  } else if (g_str_equal(method, "toggle")) {
    if (gtk_window_is_maximized(window_))
      gtk_window_unmaximize(window_);
    else
      gtk_window_maximize(window_);
  } else if (g_str_equal(method, "close")) {
    // Use the ordinary delete event so background and recording rules apply.
    Success(call);
    return gtk_window_close(window_);
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  Success(call);
}
