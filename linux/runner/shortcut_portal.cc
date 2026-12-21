#include "shortcut_portal.h"

#include <gtk/gtk.h>

#include <algorithm>
#include <utility>

#include "channel_values.h"
#include "wayland_desktop.h"

namespace {
constexpr char kDesktop[] = "org.freedesktop.portal.Desktop";
constexpr char kPath[] = "/org/freedesktop/portal/desktop";
constexpr char kShortcuts[] = "org.freedesktop.portal.GlobalShortcuts";
constexpr char kRequest[] = "org.freedesktop.portal.Request";
constexpr char kSession[] = "org.freedesktop.portal.Session";
constexpr int kTimeout = 10000;
using Ticket = std::pair<std::weak_ptr<Portal>, guint64>;

void CloseObject(GDBusConnection* bus, const char* type, std::string& path) {
  if (path.empty()) return;
  g_dbus_connection_call(bus, kDesktop, path.c_str(), type, "Close", nullptr,
                         nullptr, G_DBUS_CALL_FLAGS_NONE, kTimeout, nullptr,
                         nullptr, nullptr);
  path.clear();
}

void Option(GVariantBuilder* builder, const char* name, const char* value) {
  g_variant_builder_add(builder, "{sv}", name, g_variant_new_string(value));
}

std::string DisplayLabel(const char* label) {
  // GNOME supplies e.g. "Press <Control><Alt>d". Use the display's keyboard
  // labels for GTK accelerators. Leave already formatted portal text intact.
  const char* accel = strchr(label, '<');
  if (!accel) return label;
  guint key = 0;
  GdkModifierType modifiers{};
  gtk_accelerator_parse(accel, &key, &modifiers);
  if (!key) return label;
  g_autofree char* formatted = gtk_accelerator_get_label(key, modifiers);
  return formatted && *formatted ? formatted : label;
}

bool RestoresAssignments() {
  return IsDesktop("GNOME");
}

// Mutter can omit Deactivated when a modifier is released first. Accept a
// new press after a gap longer than the configured auto-repeat intervals.
gint64 RepeatWindow() {
  if (!RestoresAssignments()) return G_MAXINT64;
  auto* source = g_settings_schema_source_get_default();
  if (!source) return G_MAXINT64;
  g_autoptr(GSettingsSchema) schema = g_settings_schema_source_lookup(
      source, "org.gnome.desktop.peripherals.keyboard", TRUE);
  if (!schema || !g_settings_schema_has_key(schema, "delay") ||
      !g_settings_schema_has_key(schema, "repeat-interval")) return G_MAXINT64;
  g_autoptr(GSettings) keys = g_settings_new_full(schema, nullptr, nullptr);
  const gint64 longest = std::max(g_settings_get_uint(keys, "delay"),
                                  g_settings_get_uint(keys, "repeat-interval"));
  return std::max<gint64>(longest + 250, 1000) * G_TIME_SPAN_MILLISECOND;
}
}  // namespace

Portal::Portal(HotkeyHandler handler, ShortcutsChanged changed)
    : handler_(std::move(handler)), changed_(std::move(changed)) {}

Portal::~Portal() {
  CancelTimer();
  g_clear_object(&pending_);
  if (!bus_) return;
  CloseObject(bus_, kRequest, request_);
  Close(candidate_);
  Close(session_);
  Disconnect();
}

void Portal::Disconnect() {
  for (auto id : {response_, events_, session_events_}) {
    g_dbus_connection_signal_unsubscribe(bus_, id);
  }
  g_clear_object(&bus_);
  version_ = 0;
}

// A launch from a terminal may not carry the desktop id, even with an
// installed package. The registry checks the matching desktop entry. Register
// on a fresh connection before any other portal call, then let the portal
// request consent. Older portals can still derive the id from the process.
void Portal::ConnectRegistered(const char* address) {
  const auto flags = static_cast<GDBusConnectionFlags>(
      G_DBUS_CONNECTION_FLAGS_AUTHENTICATION_CLIENT |
      G_DBUS_CONNECTION_FLAGS_MESSAGE_BUS_CONNECTION);
  g_dbus_connection_new_for_address(
      address, flags, nullptr, nullptr,
      [](GObject*, GAsyncResult* result, gpointer data) {
        std::unique_ptr<Ticket> ticket(static_cast<Ticket*>(data));
        auto self = ticket->first.lock();
        g_autoptr(GDBusConnection) connection =
            g_dbus_connection_new_for_address_finish(result, nullptr);
        if (!self || !self->pending_ || self->serial_ != ticket->second) return;
        if (!connection) return self->Fail();
        self->bus_ = g_steal_pointer(&connection);
        self->Connected();
        g_dbus_connection_call(
            self->bus_, kDesktop, kPath, "org.freedesktop.host.portal.Registry",
            "Register", g_variant_new("(sa{sv})", APPLICATION_ID, nullptr),
            nullptr, G_DBUS_CALL_FLAGS_NONE, kTimeout, nullptr,
            [](GObject* bus, GAsyncResult* reply, gpointer context) {
              std::unique_ptr<Ticket> pending(static_cast<Ticket*>(context));
              g_autoptr(GVariant) result = g_dbus_connection_call_finish(
                  G_DBUS_CONNECTION(bus), reply, nullptr);
              auto portal = pending->first.lock();
              if (!portal || !portal->pending_ ||
                  portal->serial_ != pending->second) return;
              portal->QueryVersion();
            },
            ticket.release());
      },
      new Ticket(weak_from_this(), serial_));
}

void Portal::Connected() {
  response_ = g_dbus_connection_signal_subscribe(
      bus_, kDesktop, kRequest, "Response", nullptr, nullptr,
      G_DBUS_SIGNAL_FLAGS_NONE,
      [](GDBusConnection*, const char*, const char* path, const char*,
         const char*, GVariant* args, gpointer data) {
        auto* self = static_cast<Portal*>(data);
        if (!self->pending_ || self->request_ != path ||
            !g_variant_is_of_type(args, G_VARIANT_TYPE("(ua{sv})")))
          return;
        self->ClearRequest();
        guint32 status;
        g_autoptr(GVariant) result = nullptr;
        g_variant_get(args, "(u@a{sv})", &status, &result);
        self->Result(status, result);
      },
      this, nullptr);
  events_ = g_dbus_connection_signal_subscribe(
      bus_, kDesktop, kShortcuts, nullptr, kPath, nullptr,
      G_DBUS_SIGNAL_FLAGS_NONE,
      [](GDBusConnection*, const char*, const char*, const char*,
         const char* type, GVariant* args,
         gpointer data) { static_cast<Portal*>(data)->Signal(type, args); },
      this, nullptr);
  session_events_ = g_dbus_connection_signal_subscribe(
      bus_, kDesktop, kSession, "Closed", nullptr, nullptr,
      G_DBUS_SIGNAL_FLAGS_NONE,
      [](GDBusConnection*, const char*, const char* path, const char*,
         const char*, GVariant*, gpointer data) {
        auto* self = static_cast<Portal*>(data);
        if (self->candidate_ == path) return self->Fail();
        if (self->session_ != path) return;
        self->session_.clear();
        self->active_.clear();
        if (self->held_.count("dictate")) self->handler_("cancel", 0);
        self->held_.clear();
        g_autoptr(FlValue) names = fl_value_new_map();
        fl_value_set_string_take(names, "error", fl_value_new_string("portal"));
        self->changed_(names);
      },
      this, nullptr);
}

void Portal::Bind(FlMethodCall* call) {
  if (pending_) return Failure(call, "portal");
  auto* args = fl_method_call_get_args(call);
  requested_.clear();
  descriptions_.clear();
  for (const char* id : {"dictate", "show", "pause", "discard"}) {
    const char* trigger = Label(args, id);
    if (!*trigger) continue;
    requested_[id] = trigger;
    descriptions_[id] = Label(args, (std::string(id) + "Label").c_str());
  }
  if (requested_.empty()) {
    Close(session_);
    active_.clear();
    g_autoptr(FlValue) empty = fl_value_new_map();
    return Success(call, empty);
  }
  g_set_object(&pending_, call);
  if (!bus_) {
    const char* address = g_getenv("DBUS_SESSION_BUS_ADDRESS");
    if (address && *address) return ConnectRegistered(address);
    bus_ = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
    if (!bus_) return Fail();
    Connected();
  }
  if (version_) return Request(Step::kCreate);
  QueryVersion();
}

void Portal::QueryVersion() {
  g_dbus_connection_call(
      bus_, kDesktop, kPath, "org.freedesktop.DBus.Properties", "Get",
      g_variant_new("(ss)", kShortcuts, "version"), G_VARIANT_TYPE("(v)"),
      G_DBUS_CALL_FLAGS_NONE, kTimeout, nullptr,
      [](GObject* bus, GAsyncResult* result, gpointer data) {
        std::unique_ptr<Ticket> ticket(static_cast<Ticket*>(data));
        auto self = ticket->first.lock();
        if (!self || !self->pending_ || self->serial_ != ticket->second) return;
        g_autoptr(GVariant) reply = g_dbus_connection_call_finish(
            G_DBUS_CONNECTION(bus), result, nullptr);
        if (!reply) return self->Fail();
        g_autoptr(GVariant) version = nullptr;
        g_variant_get(reply, "(v)", &version);
        if (!g_variant_is_of_type(version, G_VARIANT_TYPE_UINT32)) {
          return self->Fail();
        }
        self->version_ = g_variant_get_uint32(version);
        self->Request(Step::kCreate);
      },
      new Ticket(weak_from_this(), serial_));
}

void Portal::Request(Step step) {
  step_ = step;
  ++serial_;
  std::string sender = g_dbus_connection_get_unique_name(bus_) + 1;
  std::replace(sender.begin(), sender.end(), '.', '_');
  const std::string token = "transcriber_" + std::to_string(g_random_int()) +
                            "_" + std::to_string(serial_);
  request_ = std::string(kPath) + "/request/" + sender + "/" + token;
  GVariantBuilder options;
  g_variant_builder_init(&options, G_VARIANT_TYPE_VARDICT);
  Option(&options, "handle_token", token.c_str());
  GVariant* args;
  const char* method;
  if (step == Step::kCreate) {
    method = "CreateSession";
    Option(&options, "session_handle_token", token.c_str());
    args = g_variant_new("(a{sv})", &options);
  } else if (step == Step::kList || step == Step::kVerify) {
    method = "ListShortcuts";
    args = g_variant_new("(oa{sv})", candidate_.c_str(), &options);
  } else {
    announced_.clear();
    method = "BindShortcuts";
    GVariantBuilder entries;
    g_variant_builder_init(&entries, G_VARIANT_TYPE("a(sa{sv})"));
    for (const auto& item : requested_) {
      GVariantBuilder properties;
      g_variant_builder_init(&properties, G_VARIANT_TYPE_VARDICT);
      Option(&properties, "description", descriptions_[item.first].c_str());
      Option(&properties, "preferred_trigger", item.second.c_str());
      g_variant_builder_add(&entries, "(sa{sv})", item.first.c_str(),
                            &properties);
    }
    args = g_variant_new("(oa(sa{sv})sa{sv})", candidate_.c_str(), &entries, "",
                         &options);
  }
  timeout_ = g_timeout_add_seconds(
      120,
      [](gpointer data) -> gboolean {
        auto* self = static_cast<Portal*>(data);
        self->timeout_ = 0;
        self->Fail();
        return G_SOURCE_REMOVE;
      },
      this);
  g_dbus_connection_call(
      bus_, kDesktop, kPath, kShortcuts, method, args, G_VARIANT_TYPE("(o)"),
      G_DBUS_CALL_FLAGS_NONE, kTimeout, nullptr,
      [](GObject* bus, GAsyncResult* result, gpointer data) {
        std::unique_ptr<Ticket> ticket(static_cast<Ticket*>(data));
        auto self = ticket->first.lock();
        if (!self || !self->pending_ || self->serial_ != ticket->second) return;
        g_autoptr(GVariant) reply = g_dbus_connection_call_finish(
            G_DBUS_CONNECTION(bus), result, nullptr);
        if (!reply) return self->Fail();
        const char* path = nullptr;
        g_variant_get(reply, "(&o)", &path);
        self->request_ = path;
      },
      new Ticket(weak_from_this(), serial_));
}

void Portal::Result(guint32 status, GVariant* results) {
  if (step_ == Step::kCreate) {
    const char* path = nullptr;
    if (status || !g_variant_lookup(results, "session_handle", "&s", &path) ||
        !g_variant_is_object_path(path))
      return Fail();
    candidate_ = path;
    // GNOME activates saved grants on creation and prompts on every bind.
    // KDE lists old assignments even when inactive. It requires a new bind.
    const bool restoring = Flag(fl_method_call_get_args(pending_), "restore");
    return Request(restoring && RestoresAssignments() ? Step::kList
                                                      : Step::kBind);
  }
  g_autoptr(GVariant) list =
      g_variant_lookup_value(results, "shortcuts", G_VARIANT_TYPE("a(sa{sv})"));
  Names names = Descriptions(list);
  // GNOME 48.0 can report an error even after grabbing the accelerators.
  // Only reconcile a matching change from this candidate, never a cancel.
  // Require a separate successful query of the very same live session.
  if (status == 2 && step_ == Step::kBind && RestoresAssignments() &&
      !announced_.empty() && names == announced_) {
    return Request(Step::kVerify);
  }
  if (status || (step_ == Step::kVerify && names != announced_))
    return Fail();
  CheckAssignments(names);
}

void Portal::CheckAssignments(const Names& names) {
  // Plasma can return a successful bind with an explicitly unassigned key
  // after the user cancelled the initial dialog. Keep that session so the
  // saved shortcut can be configured, but never replace a working session
  // or commit an unassigned edit.
  auto* args = fl_method_call_get_args(pending_);
  const bool configurable = step_ == Step::kBind && version_ >= 2 &&
                            session_.empty() &&
                            (Flag(args, "restore") || Flag(args, "retry"));
  for (const auto& item : requested_) {
    const auto name = names.find(item.first);
    if (name != names.end() && !name->second.empty()) continue;
    if (step_ == Step::kList) return Request(Step::kBind);
    if (name != names.end() && configurable) continue;
    return Fail();
  }
  Finish(names);
}

Portal::Names Portal::Descriptions(GVariant* array) {
  Names names;
  if (!array) return names;
  GVariantIter entries;
  g_variant_iter_init(&entries, array);
  const char* id;
  GVariant* dict;
  while (g_variant_iter_next(&entries, "(&s@a{sv})", &id, &dict)) {
    const char* label = nullptr;
    if (g_variant_lookup(dict, "trigger_description", "&s", &label) &&
        strlen(label) <= 256)
      names[id] = DisplayLabel(label);
    g_variant_unref(dict);
  }
  return names;
}

FlValue* Portal::Labels(const Names& names) {
  auto* result = fl_value_new_map();
  if (version_ >= 2) {
    fl_value_set_string_take(result, "portal", fl_value_new_string("true"));
  }
  for (const auto& item : active_) {
    const auto name = names.find(item.first);
    if (name == names.end() || name->second.empty()) {
      fl_value_set_string_take(result, "error", fl_value_new_string("portal"));
      continue;
    }
    fl_value_set_string_take(result, item.first.c_str(),
                             fl_value_new_string(name->second.c_str()));
  }
  return result;
}

std::string Portal::TakeActivation() {
  if (g_get_monotonic_time() - down_ > 2 * G_TIME_SPAN_SECOND)
    activation_.clear();
  return std::exchange(activation_, {});
}

void Portal::Signal(const char* type, GVariant* args) {
  const char* path;
  if (g_str_equal(type, "ShortcutsChanged") &&
      g_variant_is_of_type(args, G_VARIANT_TYPE("(oa(sa{sv}))"))) {
    g_autoptr(GVariant) list = nullptr;
    g_variant_get(args, "(&o@a(sa{sv}))", &path, &list);
    if (pending_ && candidate_ == path && step_ == Step::kBind) {
      announced_ = Descriptions(list);
      return;
    }
    if (session_ != path) return;
    g_autoptr(FlValue) labels = Labels(Descriptions(list));
    return changed_(labels);
  }
  if (session_.empty() ||
      !g_variant_is_of_type(args, G_VARIANT_TYPE("(osta{sv})"))) return;
  const char* id;
  guint64 timestamp;
  g_autoptr(GVariant) options = nullptr;
  g_variant_get(args, "(&o&st@a{sv})", &path, &id, &timestamp, &options);
  if (session_ != path || !active_.count(id)) return;
  if (g_str_equal(type, "Activated")) return Activate(id, options);
  if (g_str_equal(type, "Deactivated") && held_.erase(id) &&
      g_str_equal(id, "dictate")) {
    handler_("release", (g_get_monotonic_time() - down_) / 1000);
  }
}

void Portal::Activate(const char* id, GVariant* options) {
  const auto now = g_get_monotonic_time();
  const auto previous = std::exchange(held_[id], now);
  if (previous && now - previous <= repeat_window_) return;
  const bool dictate = g_str_equal(id, "dictate");
  if (dictate) {
    down_ = now;
    const char* token = nullptr;
    g_variant_lookup(options, "activation_token", "&s", &token);
    activation_ = token && strlen(token) < 4096 ? token : "";
  }
  const char* action = dictate ? "press" : id;
  if (g_str_equal(id, "pause")) action = "shortcutPause";
  if (g_str_equal(id, "discard")) action = "shortcutDiscard";
  handler_(action, 0);
}

void Portal::Fail() {
  CancelTimer();
  CloseObject(bus_, kRequest, request_);
  Close(candidate_);
  if (bus_ && session_.empty()) Disconnect();
  if (pending_) Failure(pending_, "portal");
  g_clear_object(&pending_);
}

void Portal::Finish(const Names& names) {
  Close(session_);
  session_.swap(candidate_);
  active_ = requested_;
  held_.clear();
  repeat_window_ = RepeatWindow();
  g_autoptr(FlValue) result = Labels(names);
  Success(pending_, result);
  g_clear_object(&pending_);
}

void Portal::Close(std::string& path) { CloseObject(bus_, kSession, path); }

void Portal::CancelTimer() {
  if (timeout_) g_source_remove(timeout_);
  timeout_ = 0;
}

void Portal::ClearRequest() {
  CancelTimer();
  request_.clear();
}

void Portal::Configure(FlMethodCall* call) {
  if (!bus_ || session_.empty() || version_ < 2) return Failure(call, "portal");
  g_dbus_connection_call(
      bus_, kDesktop, kPath, kShortcuts, "ConfigureShortcuts",
      g_variant_new("(osa{sv})", session_.c_str(), "", nullptr), nullptr,
      G_DBUS_CALL_FLAGS_NONE, kTimeout, nullptr,
      [](GObject* bus, GAsyncResult* result, gpointer data) {
        auto* call = FL_METHOD_CALL(data);
        g_autoptr(GVariant) reply = g_dbus_connection_call_finish(
            G_DBUS_CONNECTION(bus), result, nullptr);
        if (reply)
          Success(call);
        else
          Failure(call, "portal");
        g_object_unref(call);
      },
      g_object_ref(call));
}
