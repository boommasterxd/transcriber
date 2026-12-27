#include "idle_inhibitor.h"

#include <gtk/gtk.h>

namespace {
using Pending = std::weak_ptr<IdleInhibitor>;
constexpr char kReason[] = "Transcriber dictation";
constexpr int kTimeout = 3000;
constexpr char kSaver[] = "org.freedesktop.ScreenSaver";
constexpr char kGnome[] = "org.gnome.SessionManager";
constexpr char kPortal[] = "org.freedesktop.portal.Desktop";
}  // namespace

// Use a private connection per take. Closing it releases even an inhibition
// whose reply was lost or which completed after the user stopped dictating.
std::shared_ptr<IdleInhibitor> IdleInhibitor::Acquire() {
  auto self = std::make_shared<IdleInhibitor>();
  const char* address = g_getenv("DBUS_SESSION_BUS_ADDRESS");
  if (!address || !*address) return self;
  const auto flags = static_cast<GDBusConnectionFlags>(
      G_DBUS_CONNECTION_FLAGS_AUTHENTICATION_CLIENT |
      G_DBUS_CONNECTION_FLAGS_MESSAGE_BUS_CONNECTION);
  g_dbus_connection_new_for_address(
      address, flags, nullptr, nullptr,
      [](GObject*, GAsyncResult* result, gpointer data) {
        std::unique_ptr<Pending> pending(static_cast<Pending*>(data));
        g_autoptr(GDBusConnection) bus =
            g_dbus_connection_new_for_address_finish(result, nullptr);
        auto owner = pending->lock();
        if (!owner || !bus) return;
        owner->bus_ = g_steal_pointer(&bus);
        owner->Request();
      },
      new Pending(self));
  return self;
}

IdleInhibitor::~IdleInhibitor() {
  if (bus_) g_dbus_connection_close(bus_, nullptr, nullptr, nullptr);
  g_clear_object(&bus_);
}

void IdleInhibitor::Request() {
  constexpr guint idle = GTK_APPLICATION_INHIBIT_IDLE;
  const auto retry = [](GObject* source, GAsyncResult* result, gpointer data) {
    std::unique_ptr<Pending> pending(static_cast<Pending*>(data));
    g_autoptr(GVariant) reply = g_dbus_connection_call_finish(
        G_DBUS_CONNECTION(source), result, nullptr);
    auto owner = pending->lock();
    if (!reply && owner) owner->Request();
  };
  switch (service_++) {
    case 0:
      g_dbus_connection_call(
          bus_, kSaver, "/org/freedesktop/ScreenSaver", kSaver, "Inhibit",
          g_variant_new("(ss)", "Transcriber", kReason), G_VARIANT_TYPE("(u)"),
          G_DBUS_CALL_FLAGS_NO_AUTO_START, kTimeout, nullptr, retry,
          new Pending(weak_from_this()));
      break;
    case 1:
      g_dbus_connection_call(
          bus_, kGnome, "/org/gnome/SessionManager", kGnome, "Inhibit",
          g_variant_new("(susu)", APPLICATION_ID, 0u, kReason, idle),
          G_VARIANT_TYPE("(u)"), G_DBUS_CALL_FLAGS_NO_AUTO_START, kTimeout,
          nullptr, retry, new Pending(weak_from_this()));
      break;
    default:
      GVariantBuilder options;
      g_variant_builder_init(&options, G_VARIANT_TYPE_VARDICT);
      g_variant_builder_add(&options, "{sv}", "reason",
                            g_variant_new_string(kReason));
      g_dbus_connection_call(
          bus_, kPortal, "/org/freedesktop/portal/desktop",
          "org.freedesktop.portal.Inhibit", "Inhibit",
          g_variant_new("(sua{sv})", "", idle, &options), G_VARIANT_TYPE("(o)"),
          G_DBUS_CALL_FLAGS_NONE, kTimeout, nullptr, nullptr, nullptr);
  }
}
