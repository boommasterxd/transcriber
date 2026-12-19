#include "tray_icon.h"

#include <utility>

namespace {
constexpr char kWatcher[] = "org.kde.StatusNotifierWatcher";
constexpr char kPath[] = "/StatusNotifierWatcher";
using Pending = std::weak_ptr<TrayIcon>;
using Registration = std::pair<Pending, guint>;
}  // namespace

TrayIcon::TrayIcon(GtkWindow* window, TrayMenu::Handler handler)
    : window_(window), menu_(std::move(handler)) {}

TrayIcon::~TrayIcon() {
  if (watcher_) {
    g_signal_handlers_disconnect_by_data(watcher_, this);
    g_object_unref(watcher_);
  }
  if (bus_) {
    Withdraw();
    if (subscription_) g_dbus_connection_signal_unsubscribe(bus_, subscription_);
    if (object_) g_dbus_connection_unregister_object(bus_, object_);
    g_dbus_connection_close(bus_, nullptr, nullptr, nullptr);
    g_object_unref(bus_);
  }
  g_clear_pointer(&pixmaps_, g_variant_unref);
}

void TrayIcon::Start(bool login) {
  announce_ = login;
  // A private connection lets every panel remove the item on disconnect,
  // even when the application keeps running after disabling background mode.
  const char* address = g_getenv("DBUS_SESSION_BUS_ADDRESS");
  if (!address || !*address) return;
  const auto flags = static_cast<GDBusConnectionFlags>(
      G_DBUS_CONNECTION_FLAGS_AUTHENTICATION_CLIENT |
      G_DBUS_CONNECTION_FLAGS_MESSAGE_BUS_CONNECTION);
  g_dbus_connection_new_for_address(
      address, flags, nullptr, nullptr,
      [](GObject*, GAsyncResult* result, gpointer data) {
        std::unique_ptr<Pending> pending(static_cast<Pending*>(data));
        g_autoptr(GDBusConnection) bus =
            g_dbus_connection_new_for_address_finish(result, nullptr);
        auto self = pending->lock();
        if (self && bus) self->Connect(bus);
      },
      new Pending(shared_from_this()));
}

void TrayIcon::Connect(GDBusConnection* bus) {
  bus_ = G_DBUS_CONNECTION(g_object_ref(bus));
  if (!Export() || !menu_.Export(bus)) return;
  g_dbus_proxy_new(
      bus, G_DBUS_PROXY_FLAGS_DO_NOT_AUTO_START, nullptr, kWatcher, kPath,
      kWatcher, nullptr,
      [](GObject*, GAsyncResult* result, gpointer data) {
        std::unique_ptr<Pending> pending(static_cast<Pending*>(data));
        g_autoptr(GDBusProxy) proxy = g_dbus_proxy_new_finish(result, nullptr);
        auto self = pending->lock();
        if (!self) return;
        if (proxy) return self->Watch(proxy);
        if (self->announce_) self->Background();
      },
      new Pending(shared_from_this()));
}

void TrayIcon::Watch(GDBusProxy* proxy) {
  watcher_ = G_DBUS_PROXY(g_object_ref(proxy));
  g_signal_connect(proxy, "notify::g-name-owner",
                   G_CALLBACK(+[](GDBusProxy*, GParamSpec*, gpointer data) {
                     static_cast<TrayIcon*>(data)->Register();
                   }),
                   this);
  g_signal_connect(proxy, "g-signal",
                   G_CALLBACK(+[](GDBusProxy*, const char*, const char* signal,
                                  GVariant*, gpointer data) {
                     auto* self = static_cast<TrayIcon*>(data);
                     if (g_str_equal(signal, "StatusNotifierHostRegistered"))
                       self->Host(true);
                     if (g_str_equal(signal, "StatusNotifierHostUnregistered"))
                       self->Host(false);
                   }),
                   this);
  Register();
}

void TrayIcon::Register() {
  ++generation_;
  if (registered_) Host(false);
  registered_ = false;
  g_autofree char* owner = g_dbus_proxy_get_name_owner(watcher_);
  if (!owner) {
    if (announce_) Background();
    return;
  }
  g_autoptr(GVariant) host = g_dbus_proxy_get_cached_property(
      watcher_, "IsStatusNotifierHostRegistered");
  hosted_ = host && g_variant_is_of_type(host, G_VARIANT_TYPE_BOOLEAN) &&
            g_variant_get_boolean(host);
  g_dbus_proxy_call(
      watcher_, "RegisterStatusNotifierItem",
      g_variant_new("(s)", "/StatusNotifierItem"),
      G_DBUS_CALL_FLAGS_NO_AUTO_START, 5000, nullptr,
      [](GObject* source, GAsyncResult* result, gpointer data) {
        std::unique_ptr<Registration> pending(static_cast<Registration*>(data));
        g_autoptr(GVariant) reply =
            g_dbus_proxy_call_finish(G_DBUS_PROXY(source), result, nullptr);
        auto self = pending->first.lock();
        if (!self || self->generation_ != pending->second) return;
        self->registered_ = reply != nullptr;
        if (self->Available()) {
          self->Withdraw();
        } else if (self->announce_) {
          self->Background();
        }
      },
      new Registration(shared_from_this(), generation_));
}

void TrayIcon::Host(bool present) {
  if (present) Withdraw();
  // Disabling an indicator extension must not strand a hidden application.
  if (!present && Available() && !gtk_widget_get_visible(GTK_WIDGET(window_))) {
    gtk_window_iconify(window_);
    gtk_widget_show(GTK_WIDGET(window_));
  }
  hosted_ = present;
}
