#include "login_discovery.h"

namespace login_start {
namespace {
constexpr char kDiscovery[] = "transcriber-login-discovery";
constexpr char kRegistry[] = "org.a11y.atspi.Registry";
constexpr int kTimeoutMs = 400;

// Chromium checks the accessibility service once, often before GTK or the
// keyring is ready. Register for applications joining the desktop root only.
// The registration advertises demand without receiving window or field data.
// A private connection lets this expire without shutting down the shared
// libatspi client used by GTK and the editor.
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
  // The pending startup task owns the connection until the handoff or timeout.
  g_task_return_pointer(task, g_steal_pointer(&bus), g_object_unref);
}
}  // namespace

void PrepareDiscovery(GApplication* app) {
  auto* discovery = new Discovery();
  g_object_set_data_full(G_OBJECT(app), kDiscovery, discovery, [](gpointer data) {
    delete static_cast<Discovery*>(data);
  });
  discovery->deadline = g_timeout_add_seconds(
      15, [](gpointer data) -> gboolean {
        g_object_set_data(G_OBJECT(data), kDiscovery, nullptr);
        return G_SOURCE_REMOVE;
      }, app);
  g_task_run_in_thread(discovery->registration, Register);
}

void FinishDiscovery() {
  auto* app = g_application_get_default();
  if (app) g_object_set_data(G_OBJECT(app), kDiscovery, nullptr);
}
}  // namespace login_start
