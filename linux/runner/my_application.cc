#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#include <fontconfig/fontconfig.h>
#include <gdk/gdkwayland.h>

#include "desktop_entry.h"
#include "desktop_host.h"
#include "editor_discovery.h"
#include "flutter/generated_plugin_registrant.h"
#include "login_start.h"
#include "pcm_input.h"

struct _MyApplication {
  GtkApplication parent_instance;
  GtkWindow* window;
  DesktopHost* host;
  gboolean shutting_down;
  gboolean login;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// GTK renders the floating pill outside Flutter. Register only for this process.
static void register_pill_fonts() {
  g_autofree char* exe = g_file_read_link("/proc/self/exe", nullptr);
  if (!exe) return;
  g_autofree char* root = g_path_get_dirname(exe);
  g_autofree char* fonts = g_build_filename(
      root, "data", "flutter_assets", "assets", "fonts", "geist", nullptr);
  if (FcConfigAppFontAddDir(nullptr, reinterpret_cast<const FcChar8*>(fonts)))
    pango_font_map_changed(pango_cairo_font_map_get_default());
}

static gboolean close_window(GtkWidget*, GdkEvent*, MyApplication* self) {
  return self->host && self->host->HandleClose();
}

static void detach_window(MyApplication* self) {
  delete self->host;
  self->host = nullptr;
  self->window = nullptr;
}

static void allocate_view(GtkWidget* widget, gpointer) {
  gtk_widget_queue_allocate(widget);
  if (GTK_IS_CONTAINER(widget)) {
    gtk_container_forall(GTK_CONTAINER(widget), allocate_view, nullptr);
  }
}

static void on_window_map(GtkWidget*, FlView* view) {
  // GTK maps the descendants before the replacement Wayland toplevel exists.
  // Even at unchanged bounds the renderer needs a fresh allocation to attach
  // its subsurface to the new parent.
  allocate_view(GTK_WIDGET(view), nullptr);
}

static void first_frame(MyApplication* self, FlView*) {
  if (!self->window) return;
  // Mutter and KWin may activate a new Wayland toplevel even when GTK
  // requested an iconic start. Map it only on an explicit activation.
  if (self->login && GDK_IS_WAYLAND_DISPLAY(gdk_display_get_default())) return;
  gtk_widget_show(GTK_WIDGET(self->window));
}

static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  if (self->shutting_down) return;
  if (self->window) {
    self->login = FALSE;
    gtk_window_set_focus_on_map(self->window, TRUE);
    gtk_window_deiconify(self->window);
    gtk_window_present(self->window);
    return;
  }

  // Overlap plugin discovery with window and engine creation. This only
  // loads factories, without opening a capture device.
  PcmInput::PrepareFactories();
  register_pill_fonts();
  self->window = GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(self)));
  if (self->login && !GDK_IS_WAYLAND_DISPLAY(gdk_display_get_default())) {
    gtk_window_set_focus_on_map(self->window, FALSE);
    gtk_window_iconify(self->window);
  }
  auto* widget = GTK_WIDGET(self->window);
  gtk_widget_set_name(widget, "transcriber-main");
  auto* screen = gtk_widget_get_screen(widget);
  if (auto* rgba = gdk_screen_get_rgba_visual(screen))
    gtk_widget_set_visual(widget, rgba);
  // An empty custom titlebar asks GTK for client-side decorations while
  // retaining the native resize border, shadow and tiling state.
  auto* titlebar = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
  gtk_widget_set_no_show_all(titlebar, TRUE);
  gtk_window_set_titlebar(self->window, titlebar);
  gtk_window_set_default_size(self->window, 1180, 800);
  gtk_window_set_title(self->window, "Transcriber");
  desktop_entry::SetIcon(self->window, "blue");
  // Install before Flutter's exit-request handler. A background close must
  // never turn into an engine shutdown while dictating into another app.
  g_signal_connect(self->window, "delete-event", G_CALLBACK(close_window),
                   self);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  FlView* view = fl_view_new(project);
  // The decoration can also consume space on an uncomposited X11 desktop.
  gtk_widget_set_size_request(GTK_WIDGET(view), 360, 420);
  const GdkRGBA background = {0, 0, 0, 0};
  fl_view_set_background_color(view, &background);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(self->window), GTK_WIDGET(view));
  if (GDK_IS_WAYLAND_DISPLAY(gdk_display_get_default())) {
    g_signal_connect_object(widget, "map", G_CALLBACK(on_window_map), view,
                            G_CONNECT_AFTER);
  }
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame), self);
  // GTK needs the final frame extents before the first Wayland buffer.
  self->host =
      new DesktopHost(self->window, fl_view_get_engine(view), self->login);
  g_signal_connect_swapped(self->window, "destroy", G_CALLBACK(detach_window),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));
  fl_register_plugins(FL_PLUGIN_REGISTRY(view));
  gtk_widget_grab_focus(GTK_WIDGET(view));
}

static void my_application_open(GApplication* application, GFile** files,
                                gint count, const gchar*) {
  my_application_activate(application);
  auto* host = MY_APPLICATION(application)->host;
  if (!host) return;
  for (int i = 0; i < count && i < 8; ++i) {
    if (!g_file_is_native(files[i])) continue;
    g_autofree char* path = g_file_get_path(files[i]);
    if (path && g_utf8_validate(path, -1, nullptr)) host->Open(path);
  }
}

// A pending frame can release its reference on the raster thread. Only the
// GTK thread may finalize the view, including its input-method context.
static void last_view_ref(gpointer gtk_thread, GObject* view, gboolean last) {
  if (!last) return;
  if (g_thread_self() == gtk_thread) {
    g_object_remove_toggle_ref(view, last_view_ref, gtk_thread);
  } else {
    g_main_context_wakeup(nullptr);
  }
}

// Flutter detaches the top-level window on quit. Destroying its view queues
// an asynchronous RemoveView task that holds the engine. Complete that work
// before Mesa unloads, without forcing a second dispose or waiting forever.
static void release_view(GtkWindow* window) {
  auto* view = FL_VIEW(gtk_bin_get_child(GTK_BIN(window)));
  auto* runtime = fl_view_get_engine(view);
  // Pigeon plugins unregister channels in their destructors. Disconnect
  // handlers while the messenger can still resolve its weak engine reference.
  auto* messenger = fl_engine_get_binary_messenger(runtime);
  FL_BINARY_MESSENGER_GET_IFACE(messenger)->shutdown(messenger);
  GWeakRef engine;
  g_weak_ref_init(&engine, runtime);
  // Release GTK's current GL context so Flutter can clean up its EGL shaders.
  // Detach the view before destroying the window. A frame in flight holds a
  // reference to the view and must finish before GTK disposes its renderer.
  GWeakRef pending;
  g_weak_ref_init(&pending, view);
  g_object_add_toggle_ref(G_OBJECT(view), last_view_ref, g_thread_self());
  gdk_gl_context_clear_current();
  gtk_container_remove(GTK_CONTAINER(window), GTK_WIDGET(view));
  // GTK input methods can still be connected to the top-level window until
  // Flutter releases the view. Hide it now, but keep its signals alive.
  gtk_widget_hide(GTK_WIDGET(window));

  g_autoptr(GSource) timeout = g_timeout_source_new(1500);
  g_source_set_callback(
      timeout, [](gpointer) -> gboolean { return G_SOURCE_REMOVE; }, nullptr,
      nullptr);
  g_source_attach(timeout, nullptr);
  while (!g_source_is_destroyed(timeout)) {
    // If a frame was the last owner, transfer its final release back to GTK.
    if (auto* current = g_weak_ref_get(&pending)) g_object_unref(current);
    auto* remaining = g_weak_ref_get(&engine);
    if (!remaining) break;
    g_object_unref(remaining);
    g_main_context_iteration(nullptr, TRUE);
  }
  g_source_destroy(timeout);
  g_weak_ref_clear(&pending);
  g_weak_ref_clear(&engine);
  gtk_widget_destroy(GTK_WIDGET(window));
}

static void my_application_shutdown(GApplication* application) {
  auto* self = MY_APPLICATION(application);
  self->shutting_down = TRUE;
  if (self->window) {
    g_autoptr(GtkWindow) window = GTK_WINDOW(g_object_ref(self->window));
    detach_window(self);
    release_view(window);
  }
  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->open = my_application_open;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
}

static gint handle_options(GApplication* app, GVariantDict* options, gpointer) {
  if (!g_variant_dict_contains(options, "autostart")) return -1;
  if (!login_start::Enabled()) return 0;
  login_start::PrepareDiscovery(app);
  // An automatic launch racing a manual one must not raise or minimize an
  // existing window. Let GApplication clean up both local and remote exits.
  if (!g_application_register(app, nullptr, nullptr)) return 1;
  if (g_application_get_is_remote(app)) return 0;
  MY_APPLICATION(app)->login = TRUE;
  return -1;
}

static void my_application_init(MyApplication* self) {
  g_application_add_main_option(G_APPLICATION(self), "autostart", 0,
                                G_OPTION_FLAG_HIDDEN, G_OPTION_ARG_NONE,
                                "Start at login", nullptr);
  g_signal_connect(self, "handle-local-options", G_CALLBACK(handle_options),
                   nullptr);
}

MyApplication* my_application_new() {
  g_set_prgname(APPLICATION_ID);
  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_HANDLES_OPEN, nullptr));
}
