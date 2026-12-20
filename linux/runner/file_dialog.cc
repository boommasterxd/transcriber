#include "file_dialog.h"

#include <gdk/gdkwayland.h>
#include <gdk/gdkx.h>
#undef Success

#include <algorithm>
#include <memory>

#include "channel_values.h"

namespace {
constexpr char kPortal[] = "org.freedesktop.portal.Desktop";
constexpr char kDesktop[] = "/org/freedesktop/portal/desktop";
constexpr char kChooser[] = "org.freedesktop.portal.FileChooser";
constexpr char kRequest[] = "org.freedesktop.portal.Request";

GtkFileFilter* Filter(FlValue* args, bool save) {
  auto* filter = gtk_file_filter_new();
  gtk_file_filter_set_name(filter, Label(args, save ? "type" : "title"));
  auto* extensions = Field(args, "extensions");
  if (!extensions || fl_value_get_type(extensions) != FL_VALUE_TYPE_LIST)
    return filter;
  for (size_t i = 0; i < fl_value_get_length(extensions); ++i) {
    const auto* ext = StringValue(fl_value_get_list_value(extensions, i));
    g_autofree char* upper = g_ascii_strup(ext, -1);
    gtk_file_filter_add_pattern(filter, (std::string("*.") + ext).c_str());
    gtk_file_filter_add_pattern(filter, (std::string("*.") + upper).c_str());
  }
  return filter;
}

void Selected(FlMethodCall* call, const char* path) {
  if (!path || !g_path_is_absolute(path) || !g_utf8_validate(path, -1, nullptr))
    return Failure(call, "file");
  g_autoptr(FlValue) result = fl_value_new_string(path);
  Success(call, result);
}

void Respond(GtkDialog* dialog, gint response, gpointer data) {
  auto* call = FL_METHOD_CALL(data);
  if (response == GTK_RESPONSE_ACCEPT) {
    g_autofree char* path =
        gtk_file_chooser_get_filename(GTK_FILE_CHOOSER(dialog));
    Selected(call, path);
  } else {
    Success(call);
  }
  gtk_widget_destroy(GTK_WIDGET(dialog));
}

// Use the in-process chooser here so GTK cannot retry an unavailable portal.
void Fallback(GtkWindow* parent, FlMethodCall* call, bool save) {
  auto* args = fl_method_call_get_args(call);
  auto* dialog = gtk_file_chooser_dialog_new(
      Label(args, "title"), parent,
      save ? GTK_FILE_CHOOSER_ACTION_SAVE : GTK_FILE_CHOOSER_ACTION_OPEN,
      g_dgettext("gtk30", "_Cancel"), GTK_RESPONSE_CANCEL,
      g_dgettext("gtk30", save ? "_Save" : "_Open"), GTK_RESPONSE_ACCEPT,
      nullptr);
  auto* chooser = GTK_FILE_CHOOSER(dialog);
  if (save) {
    gtk_file_chooser_set_do_overwrite_confirmation(chooser, TRUE);
    gtk_file_chooser_set_current_name(chooser, Label(args, "name"));
  }
  gtk_file_chooser_add_filter(chooser, Filter(args, save));
  gtk_dialog_set_default_response(GTK_DIALOG(dialog), GTK_RESPONSE_ACCEPT);
  gtk_window_set_modal(GTK_WINDOW(dialog), TRUE);
  gtk_window_set_destroy_with_parent(GTK_WINDOW(dialog), TRUE);
  g_object_set_data_full(G_OBJECT(dialog), "request", g_object_ref(call),
                         g_object_unref);
  g_signal_connect(dialog, "response", G_CALLBACK(Respond), call);
  gtk_widget_show(dialog);
}

GVariant* Options(FlValue* args, bool save, const char* token) {
  GVariantBuilder options;
  g_variant_builder_init(&options, G_VARIANT_TYPE_VARDICT);
  g_variant_builder_add(&options, "{sv}", "handle_token",
                        g_variant_new_string(token));
  if (save)
    g_variant_builder_add(&options, "{sv}", "current_name",
                          g_variant_new_string(Label(args, "name")));
  g_autoptr(GtkFileFilter) filter = Filter(args, save);
  g_object_ref_sink(filter);
  GVariantBuilder filters;
  g_variant_builder_init(&filters, G_VARIANT_TYPE("a(sa(us))"));
  g_variant_builder_add_value(&filters, gtk_file_filter_to_gvariant(filter));
  g_variant_builder_add(&options, "{sv}", "filters",
                        g_variant_builder_end(&filters));
  return g_variant_builder_end(&options);
}

void Answer(FlMethodCall* call, GVariant* response) {
  if (!g_variant_is_of_type(response, G_VARIANT_TYPE("(ua{sv})")))
    return Failure(call, "file");
  guint32 status;
  g_autoptr(GVariant) results = nullptr;
  g_variant_get(response, "(u@a{sv})", &status, &results);
  if (status == 1) return Success(call);
  g_autoptr(GVariant) uris =
      g_variant_lookup_value(results, "uris", G_VARIANT_TYPE("as"));
  if (status != 0 || !uris || g_variant_n_children(uris) != 1)
    return Failure(call, "file");
  const char* uri = nullptr;
  g_variant_get_child(uris, 0, "&s", &uri);
  g_autofree char* host = nullptr;
  g_autofree char* path = g_filename_from_uri(uri, &host, nullptr);
  if (host && *host && g_ascii_strcasecmp(host, "localhost") != 0)
    return Failure(call, "file");
  Selected(call, path);
}

class Picker : public std::enable_shared_from_this<Picker> {
  using Ticket = std::shared_ptr<Picker>;

 public:
  Picker(GtkWindow* parent, FlMethodCall* call, bool save, GDBusConnection* bus)
      : parent_(parent), call_(FL_METHOD_CALL(g_object_ref(call))),
        save_(save), bus_(G_DBUS_CONNECTION(g_object_ref(bus))) {}

  ~Picker() {
    g_object_unref(call_);
    g_object_unref(bus_);
  }

  void Start() {
    // The parent owns the interaction. The method reply can arrive later.
    destroy_ = g_signal_connect_data(
        parent_, "destroy", G_CALLBACK(Destroy), new Ticket(shared_from_this()),
        [](gpointer data, GClosure*) { delete static_cast<Ticket*>(data); },
        G_CONNECT_DEFAULT);
    auto* window = gtk_widget_get_window(GTK_WIDGET(parent_));
    if (window && GDK_IS_X11_WINDOW(window)) {
      g_autofree char* handle =
          g_strdup_printf("x11:%lx", GDK_WINDOW_XID(window));
      return Send(handle);
    }
    if (window && GDK_IS_WAYLAND_WINDOW(window) &&
        gtk_widget_get_mapped(GTK_WIDGET(parent_))) {
      auto* ticket = new std::weak_ptr<Picker>(weak_from_this());
      if (gdk_wayland_window_export_handle(
              window, Exported, ticket, [](gpointer data) {
                delete static_cast<std::weak_ptr<Picker>*>(data);
              })) {
        g_set_object(&exported_, window);
        return;
      }
      delete ticket;
    }
    Send("");
  }

 private:
  static void Exported(GdkWindow*, const char* handle, gpointer data) {
    auto self = static_cast<std::weak_ptr<Picker>*>(data)->lock();
    if (self && self->destroy_)
      self->Send(handle && *handle ? std::string("wayland:") + handle : "");
  }

  static void Destroy(GtkWidget*, gpointer data) {
    auto self = *static_cast<Ticket*>(data);
    if (!self->path_.empty())
      g_dbus_connection_call(self->bus_, kPortal, self->path_.c_str(), kRequest,
                             "Close", nullptr, nullptr, G_DBUS_CALL_FLAGS_NONE,
                             5000, nullptr, nullptr, nullptr);
    self->Finish();
  }

  void Send(const std::string& parent) {
    std::string sender = g_dbus_connection_get_unique_name(bus_) + 1;
    std::replace(sender.begin(), sender.end(), '.', '_');
    const auto token = "transcriber_" + std::to_string(g_random_int());
    path_ = std::string(kDesktop) + "/request/" + sender + "/" + token;
    // Listen before sending. A fast response can precede the method reply.
    subscription_ = g_dbus_connection_signal_subscribe(
        bus_, kPortal, kRequest, "Response", nullptr, nullptr,
        G_DBUS_SIGNAL_FLAGS_NONE,
        [](GDBusConnection*, const char*, const char* path, const char*,
           const char*, GVariant* args, gpointer data) {
          static_cast<Picker*>(data)->Response(path, args);
        },
        this, nullptr);
    auto* args = fl_method_call_get_args(call_);
    auto* params = g_variant_new("(ss@a{sv})", parent.c_str(),
                                 Label(args, "title"),
                                 Options(args, save_, token.c_str()));
    g_dbus_connection_call(bus_, kPortal, kDesktop, kChooser,
                           save_ ? "SaveFile" : "OpenFile", params,
                           G_VARIANT_TYPE("(o)"), G_DBUS_CALL_FLAGS_NONE,
                           15000, nullptr, Ready, new Ticket(shared_from_this()));
  }

  static void Ready(GObject* bus, GAsyncResult* result, gpointer data) {
    std::unique_ptr<Ticket> ticket(static_cast<Ticket*>(data));
    auto& self = *ticket;
    g_autoptr(GError) error = nullptr;
    g_autoptr(GVariant) reply = g_dbus_connection_call_finish(
        G_DBUS_CONNECTION(bus), result, &error);
    if (!self->destroy_) return;
    if (reply) {
      const char* path;
      g_variant_get(reply, "(&o)", &path);
      self->path_ = path;
      self->watch_ = g_bus_watch_name_on_connection(
          self->bus_, kPortal, G_BUS_NAME_WATCHER_FLAGS_NONE, nullptr,
          [](GDBusConnection*, const char*, gpointer data) {
            auto* picker = static_cast<Picker*>(data);
            Failure(picker->call_, "file");
            picker->Finish();
          },
          self.get(), nullptr);
      return;
    }
    if (g_error_matches(error, G_DBUS_ERROR, G_DBUS_ERROR_SERVICE_UNKNOWN) ||
        g_error_matches(error, G_DBUS_ERROR, G_DBUS_ERROR_NOT_SUPPORTED) ||
        g_error_matches(error, G_DBUS_ERROR, G_DBUS_ERROR_NAME_HAS_NO_OWNER) ||
        g_error_matches(error, G_DBUS_ERROR, G_DBUS_ERROR_UNKNOWN_METHOD) ||
        g_error_matches(error, G_DBUS_ERROR, G_DBUS_ERROR_UNKNOWN_INTERFACE) ||
        g_error_matches(error, G_DBUS_ERROR, G_DBUS_ERROR_UNKNOWN_OBJECT)) {
      Fallback(self->parent_, self->call_, self->save_);
    } else {
      Failure(self->call_, "file");
    }
    self->Finish();
  }

  void Response(const char* path, GVariant* args) {
    if (path_ != path) return;
    Answer(call_, args);
    Finish();
  }

  void Finish() {
    if (watch_) g_bus_unwatch_name(watch_);
    if (subscription_) g_dbus_connection_signal_unsubscribe(bus_, subscription_);
    if (exported_ && !gdk_window_is_destroyed(exported_))
      gdk_wayland_window_unexport_handle(exported_);
    g_clear_object(&exported_);
    g_clear_signal_handler(&destroy_, parent_);
  }

  GtkWindow* parent_;
  FlMethodCall* call_;
  bool save_;
  GDBusConnection* bus_;
  GdkWindow* exported_ = nullptr;
  gulong destroy_ = 0;
  guint subscription_ = 0;
  guint watch_ = 0;
  std::string path_;
};
}  // namespace

void ChooseFile(GtkWindow* parent, FlMethodCall* call, bool save) {
  auto* app = gtk_window_get_application(parent);
  auto* bus =
      app ? g_application_get_dbus_connection(G_APPLICATION(app)) : nullptr;
  if (!bus || g_dbus_connection_is_closed(bus))
    return Fallback(parent, call, save);
  std::make_shared<Picker>(parent, call, save, bus)->Start();
}
