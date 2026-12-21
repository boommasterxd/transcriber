#include "editor_discovery.h"

#include <memory>
#include <utility>

#include "wayland_desktop.h"

namespace {
constexpr char kDiscovery[] = "transcriber-root-discovery";
constexpr char kStatus[] = "transcriber-accessibility-status";
constexpr char kRegistry[] = "org.a11y.atspi.Registry";
constexpr int kTimeoutMs = 400;
constexpr int kSettingTimeoutMs = 1500;
constexpr char kBus[] = "org.a11y.Bus";
constexpr char kPath[] = "/org/a11y/bus";
constexpr char kInterface[] = "org.a11y.Status";
constexpr char kEnabled[] = "IsEnabled";
constexpr char kProperties[] = "org.freedesktop.DBus.Properties";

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
      session, kBus, kPath, kBus, "GetAddress",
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

bool Disabled(GVariant* enabled) {
  return enabled && g_variant_is_of_type(enabled, G_VARIANT_TYPE_BOOLEAN) &&
         !g_variant_get_boolean(enabled);
}

void CheckStatus(GVariant* enabled, GObject* listener) {
  if (!Disabled(enabled)) return;
  // One attempt per disabled transition, including shortcut-only dictation.
  // No polling, settings writes or change to the verified insertion target.
  auto* current = static_cast<Discovery*>(g_object_get_data(listener, kDiscovery));
  if (!current || g_task_get_completed(current->registration))
    RegisterRoot(listener);
}

void StatusChanged(GDBusProxy*, GVariant* changes, const gchar* const*,
                   GObject* listener) {
  g_autoptr(GVariant) enabled =
      g_variant_lookup_value(changes, kEnabled, G_VARIANT_TYPE_BOOLEAN);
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
      g_dbus_proxy_get_cached_property(proxy, kEnabled);
  CheckStatus(enabled, listener);
  g_object_set_data_full(listener, kStatus, g_steal_pointer(&proxy),
                         g_object_unref);
}

bool CanEnable() {
  if (!IsDesktop("GNOME")) return false;
  auto* source = g_settings_schema_source_get_default();
  if (!source) return false;
  g_autoptr(GSettingsSchema) schema = g_settings_schema_source_lookup(
      source, "org.gnome.desktop.interface", true);
  constexpr char key[] = "toolkit-accessibility";
  if (!schema || !g_settings_schema_has_key(schema, key)) return false;
  g_autoptr(GSettings) settings = g_settings_new_full(schema, nullptr, nullptr);
  return g_settings_is_writable(settings, key);
}

enum class Status { kUnknown, kDisabled, kEnabled, kReadOnly };

Status ReadStatus(GDBusConnection* bus, const char* owner, int timeout) {
  g_autoptr(GVariant) reply = g_dbus_connection_call_sync(
      bus, owner, kPath, kProperties, "Get",
      g_variant_new("(ss)", kInterface, kEnabled),
      G_VARIANT_TYPE("(v)"), G_DBUS_CALL_FLAGS_NO_AUTO_START, timeout,
      nullptr, nullptr);
  if (!reply) return Status::kUnknown;
  g_autoptr(GVariant) value = nullptr;
  g_variant_get(reply, "(v)", &value);
  if (!g_variant_is_of_type(value, G_VARIANT_TYPE_BOOLEAN))
    return Status::kUnknown;
  return g_variant_get_boolean(value) ? Status::kEnabled : Status::kDisabled;
}

// Query only the status property. Never start watching fields during setup.
// Pin an explicit change and its verification to the same running service.
Status DiscoveryStatus(bool enable) {
  g_autoptr(GDBusConnection) bus =
      g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  if (!bus) return Status::kUnknown;
  g_autoptr(GVariant) reply = g_dbus_connection_call_sync(
      bus, "org.freedesktop.DBus", "/org/freedesktop/DBus",
      "org.freedesktop.DBus", "GetNameOwner", g_variant_new("(s)", kBus),
      G_VARIANT_TYPE("(s)"), G_DBUS_CALL_FLAGS_NO_AUTO_START, kTimeoutMs,
      nullptr, nullptr);
  if (!reply) return Status::kUnknown;
  const char* owner = nullptr;
  g_variant_get(reply, "(&s)", &owner);
  const auto status = ReadStatus(bus, owner, kTimeoutMs);
  if (status != Status::kDisabled) return status;
  if (!CanEnable()) return Status::kReadOnly;
  if (!enable) return status;
  g_autoptr(GVariant) set = g_dbus_connection_call_sync(
      bus, owner, kPath, kProperties, "Set",
      g_variant_new("(ssv)", kInterface, kEnabled, g_variant_new_boolean(true)),
      G_VARIANT_TYPE_UNIT, G_DBUS_CALL_FLAGS_NO_AUTO_START, kSettingTimeoutMs,
      nullptr, nullptr);
  return set ? ReadStatus(bus, owner, kSettingTimeoutMs) : Status::kUnknown;
}

using Callback = std::function<void(Status)>;

void RequestStatus(bool enable, Callback done) {
  g_autoptr(GTask) task = g_task_new(
      nullptr, nullptr,
      [](GObject*, GAsyncResult* result, gpointer data) {
        std::unique_ptr<Callback> callback(static_cast<Callback*>(data));
        const auto status = g_task_propagate_int(G_TASK(result), nullptr);
        (*callback)(static_cast<Status>(status));
      },
      new Callback(std::move(done)));
  g_task_set_task_data(task, GINT_TO_POINTER(enable), nullptr);
  g_task_run_in_thread(
      task, [](GTask* task, gpointer, gpointer data, GCancellable*) {
        const auto status = DiscoveryStatus(GPOINTER_TO_INT(data));
        g_task_return_int(task, static_cast<int>(status));
      });
}
}  // namespace

void field::DiscoveryHelp(std::function<void(const char*)> done) {
  RequestStatus(false, [done = std::move(done)](Status status) {
    if (status == Status::kDisabled) return done("gnome");
    if (status == Status::kReadOnly) return done("terminal");
    const bool active = status == Status::kEnabled && IsDesktop("GNOME");
    done(active ? "gnomeEnabled" : "general");
  });
}

void field::EnableDiscovery(std::function<void(bool)> done) {
  if (!IsDesktop("GNOME")) return done(false);
  RequestStatus(true, [done = std::move(done)](Status status) {
    done(status == Status::kEnabled);
  });
}

void field::WatchDiscovery(GObject* listener) {
  auto* weak = new GWeakRef();
  g_weak_ref_init(weak, listener);
  g_dbus_proxy_new_for_bus(
      G_BUS_TYPE_SESSION, G_DBUS_PROXY_FLAGS_DO_NOT_AUTO_START, nullptr,
      kBus, kPath, kInterface, nullptr,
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
