#include "tray_menu.h"

#include <utility>

namespace {
constexpr char kMenu[] = "com.canonical.dbusmenu";
constexpr char kInterface[] = R"xml(
<node><interface name="com.canonical.dbusmenu">
  <property name="Version" type="u" access="read"/>
  <property name="TextDirection" type="s" access="read"/>
  <property name="Status" type="s" access="read"/>
  <property name="IconThemePath" type="as" access="read"/>
  <method name="GetLayout">
    <arg type="i"/><arg type="i"/><arg type="as"/>
    <arg direction="out" type="u"/><arg direction="out" type="(ia{sv}av)"/>
  </method>
  <method name="GetGroupProperties">
    <arg type="ai"/><arg type="as"/><arg direction="out" type="a(ia{sv})"/>
  </method>
  <method name="GetProperty">
    <arg type="i"/><arg type="s"/><arg direction="out" type="v"/>
  </method>
  <method name="Event">
    <arg type="i"/><arg type="s"/><arg type="v"/><arg type="u"/>
  </method>
  <method name="EventGroup">
    <arg type="a(isvu)"/><arg direction="out" type="ai"/>
  </method>
  <method name="AboutToShow">
    <arg type="i"/><arg direction="out" type="b"/>
  </method>
  <method name="AboutToShowGroup">
    <arg type="ai"/><arg direction="out" type="ai"/><arg direction="out" type="ai"/>
  </method>
  <signal name="LayoutUpdated"><arg type="u"/><arg type="i"/></signal>
</interface></node>)xml";

GVariant* Property(const char* name) {
  if (g_str_equal(name, "Version")) return g_variant_new_uint32(3);
  if (g_str_equal(name, "Status")) return g_variant_new_string("normal");
  if (g_str_equal(name, "TextDirection")) return g_variant_new_string("ltr");
  return g_variant_new_strv(nullptr, 0);
}

int Click(GVariant* event) {
  int id;
  const char* type;
  g_variant_get_child(event, 0, "i", &id);
  g_variant_get_child(event, 1, "&s", &type);
  return g_str_equal(type, "clicked") && (id == 1 || id == 2) ? id : 0;
}

int FirstClick(GVariant* events) {
  const auto count = g_variant_n_children(events);
  if (count > 64) return 0;
  for (gsize i = 0; i < count; ++i) {
    g_autoptr(GVariant) event = g_variant_get_child_value(events, i);
    if (const auto id = Click(event)) return id;
  }
  return 0;
}
}  // namespace

TrayMenu::TrayMenu(Handler handler) : handler_(std::move(handler)) {}

TrayMenu::~TrayMenu() {
  if (object_) g_dbus_connection_unregister_object(bus_, object_);
  g_clear_object(&bus_);
}

bool TrayMenu::Export(GDBusConnection* bus) {
  static const GDBusInterfaceVTable callbacks = {
      [](GDBusConnection*, const char*, const char*, const char*,
         const char* method, GVariant* args, GDBusMethodInvocation* reply,
         gpointer data) {
        static_cast<TrayMenu*>(data)->Call(method, args, reply);
      },
      [](GDBusConnection*, const char*, const char*, const char*,
         const char* name, GError**, gpointer) { return Property(name); },
      nullptr,
      {}};
  g_autoptr(GDBusNodeInfo) node =
      g_dbus_node_info_new_for_xml(kInterface, nullptr);
  if (!node) return false;
  bus_ = G_DBUS_CONNECTION(g_object_ref(bus));
  object_ = g_dbus_connection_register_object(
      bus, "/Menu", node->interfaces[0], &callbacks, this, nullptr, nullptr);
  return object_ != 0;
}

void TrayMenu::Label(const char* open, const char* quit) {
  if (open_ == open && quit_ == quit) return;
  open_ = open;
  quit_ = quit;
  ++revision_;
  if (bus_) {
    g_dbus_connection_emit_signal(bus_, nullptr, "/Menu", kMenu,
                                  "LayoutUpdated",
                                  g_variant_new("(ui)", revision_, 0), nullptr);
  }
}

GVariant* TrayMenu::Properties(int id) const {
  GVariantBuilder props;
  g_variant_builder_init(&props, G_VARIANT_TYPE_VARDICT);
  if (id == 0) {
    g_variant_builder_add(&props, "{sv}", "children-display",
                          g_variant_new_string("submenu"));
  } else {
    const auto& text = id == 1 ? open_ : quit_;
    g_variant_builder_add(&props, "{sv}", "label",
                          g_variant_new_string(text.c_str()));
  }
  return g_variant_builder_end(&props);
}

GVariant* TrayMenu::Layout(int id, int depth) const {
  GVariantBuilder children;
  g_variant_builder_init(&children, G_VARIANT_TYPE("av"));
  if (id == 0 && depth != 0) {
    for (int child : {1, 2}) {
      g_variant_builder_add(&children, "v", Layout(child, 0));
    }
  }
  return g_variant_new("(i@a{sv}av)", id, Properties(id), &children);
}

GVariant* TrayMenu::Group(GVariant* args) const {
  g_autoptr(GVariant) ids = g_variant_get_child_value(args, 0);
  GVariantBuilder items;
  g_variant_builder_init(&items, G_VARIANT_TYPE("a(ia{sv})"));
  const auto count = g_variant_n_children(ids);
  for (gsize i = 0; i < (count ? MIN(count, 64) : 3); ++i) {
    int id = static_cast<int>(i);
    if (count) g_variant_get_child(ids, i, "i", &id);
    if (id >= 0 && id <= 2)
      g_variant_builder_add(&items, "(i@a{sv})", id, Properties(id));
  }
  return g_variant_new("(a(ia{sv}))", &items);
}

void TrayMenu::Call(const char* method, GVariant* args,
                    GDBusMethodInvocation* reply) {
  GVariant* result = nullptr;
  int action = 0;
  if (g_str_equal(method, "GetLayout")) {
    int id;
    int depth;
    g_variant_get_child(args, 0, "i", &id);
    g_variant_get_child(args, 1, "i", &depth);
    if (id >= 0 && id <= 2) {
      result = g_variant_new("(u@(ia{sv}av))", revision_, Layout(id, depth));
    }
  } else if (g_str_equal(method, "GetGroupProperties")) {
    result = Group(args);
  } else if (g_str_equal(method, "GetProperty")) {
    int id;
    const char* name;
    g_variant_get(args, "(i&s)", &id, &name);
    g_autoptr(GVariant) props = g_variant_ref_sink(Properties(id));
    g_autoptr(GVariant) value = g_variant_lookup_value(props, name, nullptr);
    if (value && id >= 0 && id <= 2) result = g_variant_new("(v)", value);
  } else if (g_str_equal(method, "AboutToShow")) {
    result = g_variant_new("(b)", FALSE);
  } else if (g_str_equal(method, "AboutToShowGroup")) {
    result = g_variant_new("(aiai)", nullptr, nullptr);
  } else if (g_str_equal(method, "Event")) {
    action = Click(args);
    result = g_variant_new("()");
  } else if (g_str_equal(method, "EventGroup")) {
    g_autoptr(GVariant) events = g_variant_get_child_value(args, 0);
    action = FirstClick(events);
    result = g_variant_new("(ai)", nullptr);
  }
  if (!result) {
    g_dbus_method_invocation_return_error_literal(
        reply, G_DBUS_ERROR, G_DBUS_ERROR_INVALID_ARGS, "Unknown menu item");
    return;
  }
  g_dbus_method_invocation_return_value(reply, result);
  if (action) handler_(action == 1 ? Action::kOpen : Action::kQuit);
}
