#include "tray_icon.h"

#include <utility>

// GNOME without an indicator host still offers a notification list. The
// app can always be reopened by launching it again.
namespace {
constexpr char kName[] = "org.freedesktop.Notifications";
constexpr char kPath[] = "/org/freedesktop/Notifications";
using Ticket = std::pair<std::weak_ptr<TrayIcon>, guint>;

void Close(GDBusConnection* bus, guint id) {
  g_dbus_connection_call(bus, kName, kPath, kName, "CloseNotification",
                         g_variant_new("(u)", id), nullptr,
                         G_DBUS_CALL_FLAGS_NO_AUTO_START, 2000, nullptr,
                         nullptr, nullptr);
}

GVariant* Hints(GtkWindow* window) {
  GVariantBuilder hints;
  g_variant_builder_init(&hints, G_VARIANT_TYPE_VARDICT);
  g_variant_builder_add(&hints, "{sv}", "suppress-sound",
                        g_variant_new_boolean(TRUE));
  g_variant_builder_add(&hints, "{sv}", "desktop-entry",
                        g_variant_new_string(APPLICATION_ID));
  auto* icon = gtk_window_get_icon(window);
  if (icon) {
    g_autoptr(GdkPixbuf) scaled =
        gdk_pixbuf_scale_simple(icon, 64, 64, GDK_INTERP_BILINEAR);
    if (scaled) {
      auto* bytes = g_variant_new_fixed_array(
          G_VARIANT_TYPE_BYTE, gdk_pixbuf_read_pixels(scaled),
          gdk_pixbuf_get_byte_length(scaled), 1);
      g_variant_builder_add(
          &hints, "{sv}", "image-data",
          g_variant_new("(iiibii@ay)", 64, 64, gdk_pixbuf_get_rowstride(scaled),
                        gdk_pixbuf_get_has_alpha(scaled), 8,
                        gdk_pixbuf_get_n_channels(scaled), bytes));
    }
  }
  return g_variant_builder_end(&hints);
}
}  // namespace

void TrayIcon::Label(const char* open, const char* quit, const char* running) {
  menu_.Label(open, quit);
  open_label_ = open;
  quit_label_ = quit;
  running_ = running;
}

void TrayIcon::Background() {
  if (!bus_ || Available() || notice_ || running_.empty()) return;
  if (!subscription_) {
    subscription_ = g_dbus_connection_signal_subscribe(
        bus_, kName, kName, nullptr, kPath, nullptr, G_DBUS_SIGNAL_FLAGS_NONE,
        [](GDBusConnection*, const char*, const char*, const char*,
           const char* signal, GVariant* args, gpointer data) {
          static_cast<TrayIcon*>(data)->Notification(signal, args);
        },
        this, nullptr);
  }
  const char* actions[] = {"default", "", "open", open_label_.c_str(), "quit",
                           quit_label_.c_str(), nullptr};
  auto* args = g_variant_new("(susss^as@a{sv}i)", "Transcriber", 0u, "",
                             running_.c_str(), "", actions, Hints(window_), 0);
  g_dbus_connection_call(
      bus_, kName, kPath, kName, "Notify", args, G_VARIANT_TYPE("(u)"),
      G_DBUS_CALL_FLAGS_NONE, 3000, nullptr,
      [](GObject* source, GAsyncResult* result, gpointer data) {
        std::unique_ptr<Ticket> ticket(static_cast<Ticket*>(data));
        auto* bus = G_DBUS_CONNECTION(source);
        g_autoptr(GVariant) reply =
            g_dbus_connection_call_finish(bus, result, nullptr);
        if (!reply) return;
        guint id;
        g_variant_get(reply, "(u)", &id);
        auto self = ticket->first.lock();
        if (self && self->revision_ == ticket->second && !self->Available())
          self->notice_ = id;
        else
          Close(bus, id);
      },
      new Ticket(shared_from_this(), ++revision_));
}

void TrayIcon::Withdraw() {
  announce_ = false;
  ++revision_;
  if (notice_) Close(bus_, std::exchange(notice_, 0u));
}

void TrayIcon::Notification(const char* signal, GVariant* args) {
  if (!notice_) return;
  guint id;
  if (g_str_equal(signal, "NotificationClosed") &&
      g_variant_is_of_type(args, G_VARIANT_TYPE("(uu)"))) {
    g_variant_get_child(args, 0, "u", &id);
    if (id == notice_) notice_ = 0;
    return;
  }
  if (!g_variant_is_of_type(args, G_VARIANT_TYPE("(us)"))) return;
  const char* value;
  g_variant_get(args, "(u&s)", &id, &value);
  if (id != notice_) return;
  if (g_str_equal(signal, "ActivationToken")) {
    if (strlen(value) <= 4096) {
      activation_ = value;
      activation_time_ = g_get_monotonic_time();
    }
  } else if (g_str_equal(signal, "ActionInvoked")) {
    if (g_str_equal(value, "default") || g_str_equal(value, "open"))
      menu_.Open();
    else if (g_str_equal(value, "quit"))
      menu_.Quit();
  }
}
