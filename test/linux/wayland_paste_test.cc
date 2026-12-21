#include "wayland_paste.h"

#include <optional>
#include <utility>

namespace {
constexpr char kSession[] = "/org/freedesktop/portal/desktop/session/test";
constexpr char kSessionInterface[] = "org.freedesktop.portal.Session";
constexpr char kRegistry[] = "org.freedesktop.host.portal.Registry";
constexpr char kRequest[] = "org.freedesktop.portal.Request";
int key_pastes = 0;

constexpr char kPortalXml[] = R"xml(
<node>
  <interface name="org.freedesktop.host.portal.Registry">
    <method name="Register"><arg type="s"/><arg type="a{sv}"/></method>
  </interface>
  <interface name="org.freedesktop.portal.RemoteDesktop">
    <method name="CreateSession"><arg type="a{sv}"/><arg type="o" direction="out"/></method>
    <method name="SelectDevices"><arg type="o"/><arg type="a{sv}"/><arg type="o" direction="out"/></method>
    <method name="Start"><arg type="o"/><arg type="s"/><arg type="a{sv}"/><arg type="o" direction="out"/></method>
  </interface>
  <interface name="org.freedesktop.portal.Clipboard">
    <method name="RequestClipboard"><arg type="o"/><arg type="a{sv}"/></method>
    <method name="SetSelection"><arg type="o"/><arg type="a{sv}"/></method>
  </interface>
  <interface name="org.freedesktop.portal.Session">
    <method name="Close"/>
  </interface>
</node>
)xml";

void Until(const std::function<bool()>& condition) {
  bool expired = false;
  const guint timer = g_timeout_add(4000, [](gpointer data) -> gboolean {
    *static_cast<bool*>(data) = true;
    return G_SOURCE_REMOVE;
  }, &expired);
  while (!condition() && !expired) g_main_context_iteration(nullptr, TRUE);
  g_assert_false(expired);
  g_source_remove(timer);
}

class Portal {
 public:
  Portal();
  ~Portal();
  int offers = 0;
  void Selection(bool owned);
  void Revoke();

 private:
  void Emit(const char* path, const char* type, const char* signal, GVariant* args);
  void Call(const char* method, GVariant* args, GDBusMethodInvocation* reply);
  void Request(const char* method, GVariant* args, GDBusMethodInvocation* reply);

  GDBusConnection* bus_ = nullptr;
  GDBusNodeInfo* info_ = nullptr;
  guint registrations_[4]{};
};

Portal::Portal() {
  g_autoptr(GError) error = nullptr;
  bus_ = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, &error);
  g_assert_no_error(error);
  g_autoptr(GVariant) name = g_dbus_connection_call_sync(
      bus_, "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
      "RequestName", g_variant_new("(su)", paste::kBus, 4u),
      G_VARIANT_TYPE("(u)"), G_DBUS_CALL_FLAGS_NONE, 2000, nullptr, &error);
  g_assert_no_error(error);
  guint result = 0;
  g_variant_get(name, "(u)", &result);
  g_assert_true(result == 1 || result == 4);
  info_ = g_dbus_node_info_new_for_xml(kPortalXml, &error);
  g_assert_no_error(error);
  static const GDBusInterfaceVTable vtable{
      [](GDBusConnection*, const char*, const char*, const char*,
         const char* method, GVariant* args, GDBusMethodInvocation* reply,
         gpointer data) { static_cast<Portal*>(data)->Call(method, args, reply); },
      nullptr, nullptr, {}};
  const char* types[] = {kRegistry, paste::kRemote, paste::kClipboard, kSessionInterface};
  for (int i = 0; i < 4; ++i) {
    auto* interface = g_dbus_node_info_lookup_interface(info_, types[i]);
    registrations_[i] = g_dbus_connection_register_object(
        bus_, i == 3 ? kSession : paste::kPath, interface,
        &vtable, this, nullptr, &error);
    g_assert_no_error(error);
    g_assert_true(registrations_[i] > 0);
  }
}

Portal::~Portal() {
  for (auto id : registrations_) g_dbus_connection_unregister_object(bus_, id);
  g_dbus_node_info_unref(info_);
  g_object_unref(bus_);
}

void Portal::Emit(const char* path, const char* type, const char* signal,
                  GVariant* args) {
  g_autoptr(GError) error = nullptr;
  g_dbus_connection_emit_signal(bus_, nullptr, path, type, signal, args, &error);
  g_assert_no_error(error);
}

void Portal::Selection(bool owned) {
  GVariantBuilder opts;
  g_variant_builder_init(&opts, G_VARIANT_TYPE_VARDICT);
  g_variant_builder_add(&opts, "{sv}", "session_is_owner", g_variant_new_boolean(owned));
  g_variant_builder_add(&opts, "{sv}", "mime_types", g_variant_new_strv(nullptr, 0));
  Emit(paste::kPath, paste::kClipboard, "SelectionOwnerChanged",
       g_variant_new("(oa{sv})", kSession, &opts));
}

void Portal::Revoke() {
  Emit(kSession, kSessionInterface, "Closed", g_variant_new("()"));
}

void Portal::Call(const char* method, GVariant* args, GDBusMethodInvocation* reply) {
  if (g_str_equal(method, "SetSelection")) {
    // A restoration from an earlier session is not a new dictation offer.
    g_autoptr(GVariant) options = g_variant_get_child_value(args, 1);
    g_autoptr(GVariant) types =
        g_variant_lookup_value(options, "mime_types", G_VARIANT_TYPE("as"));
    g_assert_nonnull(types);
    g_auto(GStrv) names = g_variant_dup_strv(types, nullptr);
    if (g_strv_contains(names, "x-kde-passwordManagerHint")) ++offers;
  } else if (!g_str_equal(method, "Close") &&
             !g_str_equal(method, "Register") && !g_str_equal(method, "RequestClipboard")) {
    return Request(method, args, reply);
  }
  g_dbus_method_invocation_return_value(reply, nullptr);
}

void Portal::Request(const char* method, GVariant* args, GDBusMethodInvocation* reply) {
  const bool create = g_str_equal(method, "CreateSession");
  const bool select = g_str_equal(method, "SelectDevices");
  g_autoptr(GVariant) options = g_variant_get_child_value(args, create ? 0 : select ? 1 : 2);
  const char* token = nullptr;
  g_assert_true(g_variant_lookup(options, "handle_token", "&s", &token));
  std::string sender = g_dbus_method_invocation_get_sender(reply) + 1;
  for (auto& ch : sender) {
    if (ch == '.') ch = '_';
  }
  const auto path = std::string(paste::kPath) + "/request/" + sender + "/" + token;
  GVariantBuilder result;
  g_variant_builder_init(&result, G_VARIANT_TYPE_VARDICT);
  if (create) {
    g_variant_builder_add(&result, "{sv}", "session_handle", g_variant_new_string(kSession));
  } else if (!select) {
    Selection(false);
    g_variant_builder_add(&result, "{sv}", "devices", g_variant_new_uint32(1));
    g_variant_builder_add(&result, "{sv}", "clipboard_enabled", g_variant_new_boolean(TRUE));
  }
  g_dbus_method_invocation_return_value(reply, g_variant_new("(o)", path.c_str()));
  Emit(path.c_str(), kRequest, "Response", g_variant_new("(ua{sv})", 0u, &result));
}

struct Attempt {
  explicit Attempt(Portal& portal) : portal(portal), offers_before(portal.offers) {
    key_pastes = 0;
    host = std::make_shared<paste::WaylandPaste>(
        [this] { ++lost; }, [](const std::string&) {},
        [](int, bool) { g_assert_not_reached(); return false; });
    host->Remember("test_grant");
    host->Paste("synthetic draft", g_get_monotonic_time() - G_TIME_SPAN_SECOND,
                [this] {
                  if (auto trigger = std::exchange(before_check, {})) trigger();
                  return same_target;
                },
                [this](InsertResult value) {
                  g_assert_false(result.has_value());
                  result = value;
                });
    Until([this] { return this->portal.offers > offers_before; });
  }

  void Closed(InsertResult expected, int keys) {
    Until([this] { return result && lost == 1; });
    g_assert_true(result == expected);
    g_assert_true(key_pastes == keys);
    g_assert_true(lost == 1);
    g_assert_false(host->Ready());
  }

  Portal& portal;
  const int offers_before;
  bool same_target = true;
  int lost = 0;
  std::optional<InsertResult> result;
  std::function<void()> before_check;
  std::shared_ptr<paste::WaylandPaste> host;
};

void TargetChanged(Portal& portal) {
  Attempt attempt(portal);
  attempt.same_target = false;
  portal.Selection(true);
  Until([&] { return attempt.result.has_value(); });
  attempt.host->Close();
  attempt.Closed(InsertResult::kNotSent, 0);
}

void RevokedBeforeDispatch(Portal& portal) {
  Attempt attempt(portal);
  attempt.before_check = [&] {
    portal.Revoke();
    portal.Selection(true);
    Until([&] { return attempt.lost == 1; });
  };
  portal.Selection(true);
  attempt.Closed(InsertResult::kNotSent, 0);
}

void RevokedAfterDispatch(Portal& portal) {
  Attempt attempt(portal);
  portal.Selection(true);
  Until([] { return key_pastes == 1; });
  portal.Revoke();
  portal.Selection(true);
  attempt.Closed(InsertResult::kUncertain, 1);
}
}  // namespace

// Only the compositor's virtual keyboard endpoint is replaced in this binary.
// The production portal session, target checks, clipboard and result stay in use.
namespace paste {
Keyboard::~Keyboard() = default;
void Keyboard::Connect(GDBusConnection*, const std::string&, Status status) {
  status(true);
}
bool Keyboard::Paste() {
  ++key_pastes;
  return true;
}
}  // namespace paste

int main(int argc, char** argv) {
  g_test_init(&argc, &argv, nullptr);
  auto* bus = g_test_dbus_new(G_TEST_DBUS_NONE);
  g_test_dbus_up(bus);
  {
    Portal portal;
    TargetChanged(portal);
    RevokedBeforeDispatch(portal);
    RevokedAfterDispatch(portal);
  }
  g_test_dbus_down(bus);
  g_object_unref(bus);
}
