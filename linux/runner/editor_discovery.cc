#include "editor_discovery.h"

namespace {
constexpr char kDiscovery[] = "transcriber-root-discovery";
constexpr char kStatus[] = "transcriber-accessibility-status";
constexpr char kRegistry[] = "org.a11y.atspi.Registry";
constexpr int kTimeoutMs = 400;

// Chromium checks the accessibility service once, often before GTK or the
// keyring is ready. Register for applications joining the desktop root only.
// The registration advertises demand without receiving window or field data.
// The launcher tracks demand by bus connection. Re-registering the shared
// GTK client cannot repair a disabled status for an already known client.
struct Discovery {
  GCancellable* stop = g_cancellable_new();
  GTask* registration = g_task_new(nullptr, stop, nullptr, nullptr);
  guint deadline = 0;

  ~Discovery() {
    if (deadline) g_source_remove(deadline);
    g_cancellable_cancel(stop);
    g_object_unref(registration);
    g_object_unref(stop);
  }
};

GDBusConnection* Connect(GCancellable* stop) {
  g_autoptr(GDBusConnection) session =
      g_bus_get_sync(G_BUS_TYPE_SESSION, stop, nullptr);
  if (!session) return nullptr;
  g_autoptr(GVariant) result = g_dbus_connection_call_sync(
      session, "org.a11y.Bus", "/org/a11y/bus", "org.a11y.Bus", "GetAddress",
      nullptr, G_VARIANT_TYPE("(s)"), G_DBUS_CALL_FLAGS_NONE, kTimeoutMs,
      stop, nullptr);
  if (!result) return nullptr;
  const char* address = nullptr;
  g_variant_get(result, "(&s)", &address);
  if (!g_str_has_prefix(address, "unix:")) return nullptr;
  const auto flags = static_cast<GDBusConnectionFlags>(
      G_DBUS_CONNECTION_FLAGS_AUTHENTICATION_CLIENT |
      G_DBUS_CONNECTION_FLAGS_MESSAGE_BUS_CONNECTION);
  return g_dbus_connection_new_for_address_sync(address, flags, nullptr,
                                                stop, nullptr);
}

void Register(GTask* task, gpointer, gpointer, GCancellable* stop) {
  g_autoptr(GDBusConnection) bus = Connect(stop);
  if (!bus) return g_task_return_boolean(task, false);
  g_autoptr(GVariant) reply = g_dbus_connection_call_sync(
      bus, kRegistry, "/org/a11y/atspi/registry", kRegistry, "RegisterEvent",
      g_variant_new("(sass)", "Object:ChildrenChanged:Add", nullptr, kRegistry),
      nullptr, G_DBUS_CALL_FLAGS_NONE, kTimeoutMs, stop, nullptr);
  if (!reply) return g_task_return_boolean(task, false);
  // The owner retains the connection until the listener or login task ends.
  g_task_return_pointer(task, g_steal_pointer(&bus), g_object_unref);
}

Discovery* RegisterRoot(GObject* owner) {
  auto* discovery = new Discovery();
  g_object_set_data_full(owner, kDiscovery, discovery, [](gpointer data) {
    delete static_cast<Discovery*>(data);
  });
  g_task_run_in_thread(discovery->registration, Register);
  return discovery;
}

void CheckStatus(GVariant* enabled, GObject* listener) {
  if (!enabled || !g_variant_is_of_type(enabled, G_VARIANT_TYPE_BOOLEAN) ||
      g_variant_get_boolean(enabled))
    return;
  // One attempt per disabled transition, including shortcut-only dictation.
  // No polling, settings writes or change to the verified insertion target.
  auto* current = static_cast<Discovery*>(g_object_get_data(listener, kDiscovery));
  if (!current || g_task_get_completed(current->registration))
    RegisterRoot(listener);
}

void StatusChanged(GDBusProxy*, GVariant* changes, const gchar* const*,
                   GObject* listener) {
  g_autoptr(GVariant) enabled =
      g_variant_lookup_value(changes, "IsEnabled", G_VARIANT_TYPE_BOOLEAN);
  CheckStatus(enabled, listener);
}

void StatusReady(GObject*, GAsyncResult* result, gpointer data) {
  auto* weak = static_cast<GWeakRef*>(data);
  g_autoptr(GObject) listener = G_OBJECT(g_weak_ref_get(weak));
  g_weak_ref_clear(weak);
  delete weak;
  g_autoptr(GDBusProxy) proxy =
      g_dbus_proxy_new_for_bus_finish(result, nullptr);
  if (!listener || !proxy) return;
  g_signal_connect_object(proxy, "g-properties-changed",
                          G_CALLBACK(StatusChanged), listener, G_CONNECT_DEFAULT);
  g_autoptr(GVariant) enabled =
      g_dbus_proxy_get_cached_property(proxy, "IsEnabled");
  CheckStatus(enabled, listener);
  g_object_set_data_full(listener, kStatus, g_steal_pointer(&proxy),
                         g_object_unref);
}
}  // namespace

void field::WatchDiscovery(GObject* listener) {
  auto* weak = new GWeakRef();
  g_weak_ref_init(weak, listener);
  g_dbus_proxy_new_for_bus(
      G_BUS_TYPE_SESSION, G_DBUS_PROXY_FLAGS_DO_NOT_AUTO_START, nullptr,
      "org.a11y.Bus", "/org/a11y/bus", "org.a11y.Status", nullptr,
      StatusReady, weak);
}

namespace login_start {
void PrepareDiscovery(GApplication* app) {
  auto* discovery = RegisterRoot(G_OBJECT(app));
  discovery->deadline = g_timeout_add_seconds(
      15, [](gpointer data) -> gboolean {
        g_object_set_data(G_OBJECT(data), kDiscovery, nullptr);
        return G_SOURCE_REMOVE;
      }, app);
}

void FinishDiscovery() {
  auto* app = g_application_get_default();
  if (app) g_object_set_data(G_OBJECT(app), kDiscovery, nullptr);
}
}  // namespace login_start
