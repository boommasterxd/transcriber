#include <utility>
#include <vector>

#include "tray_icon.h"

namespace {
constexpr char kInterface[] = R"xml(
<node><interface name="org.kde.StatusNotifierItem">
  <property name="Category" type="s" access="read"/>
  <property name="Id" type="s" access="read"/>
  <property name="Title" type="s" access="read"/>
  <property name="Status" type="s" access="read"/>
  <property name="WindowId" type="i" access="read"/>
  <property name="IconThemePath" type="s" access="read"/>
  <property name="IconName" type="s" access="read"/>
  <property name="IconPixmap" type="a(iiay)" access="read"/>
  <property name="Menu" type="o" access="read"/>
  <property name="ItemIsMenu" type="b" access="read"/>
  <property name="ToolTip" type="(sa(iiay)ss)" access="read"/>
  <signal name="NewIcon"/>
  <method name="Activate"><arg type="i"/><arg type="i"/></method>
  <method name="SecondaryActivate"><arg type="i"/><arg type="i"/></method>
  <method name="ContextMenu"><arg type="i"/><arg type="i"/></method>
  <method name="ProvideXdgActivationToken"><arg type="s"/></method>
  <method name="Scroll"><arg type="i"/><arg type="s"/></method>
</interface></node>)xml";

// StatusNotifierItem pixmaps use network-order ARGB, not GdkPixbuf's RGBA.
// Resolve the bundled icon once so a running AppImage needs no installed theme.
GVariant* Pixels(GdkPixbuf* icon, int size) {
  g_autoptr(GdkPixbuf) scaled =
      gdk_pixbuf_scale_simple(icon, size, size, GDK_INTERP_BILINEAR);
  const int channels = gdk_pixbuf_get_n_channels(scaled);
  const int stride = gdk_pixbuf_get_rowstride(scaled);
  const auto* pixels = gdk_pixbuf_read_pixels(scaled);
  std::vector<guint8> argb;
  const auto side = static_cast<gsize>(size);
  argb.reserve(side * side * 4);
  for (int y = 0; y < size; ++y) {
    for (int x = 0; x < size; ++x) {
      const auto* source = pixels + y * stride + x * channels;
      argb.push_back(channels == 4 ? source[3] : 255);
      argb.insert(argb.end(), source, source + 3);
    }
  }
  return g_variant_new_fixed_array(G_VARIANT_TYPE_BYTE, argb.data(),
                                   argb.size(), 1);
}

GVariant* Pixmaps(GdkPixbuf* icon) {
  GVariantBuilder images;
  g_variant_builder_init(&images, G_VARIANT_TYPE("a(iiay)"));
  for (const int size : {16, 22, 32, 48, 64}) {
    g_variant_builder_add(&images, "(ii@ay)", size, size, Pixels(icon, size));
  }
  return g_variant_ref_sink(g_variant_builder_end(&images));
}
}  // namespace

void TrayIcon::RefreshIcon() {
  auto* icon = gtk_window_get_icon(window_);
  if (!object_ || !icon) return;
  g_clear_pointer(&pixmaps_, g_variant_unref);
  pixmaps_ = Pixmaps(icon);
  g_dbus_connection_emit_signal(bus_, nullptr, "/StatusNotifierItem",
                                "org.kde.StatusNotifierItem", "NewIcon",
                                nullptr, nullptr);
}

bool TrayIcon::Export() {
  auto* icon = gtk_window_get_icon(window_);
  if (!icon) return false;
  pixmaps_ = Pixmaps(icon);
  static const GDBusInterfaceVTable callbacks = {
      [](GDBusConnection*, const char*, const char*, const char*,
         const char* method, GVariant* args, GDBusMethodInvocation* reply,
         gpointer data) {
        static_cast<TrayIcon*>(data)->Activate(method, args);
        g_dbus_method_invocation_return_value(reply, nullptr);
      },
      [](GDBusConnection*, const char*, const char*, const char*,
         const char* name, GError**, gpointer data) {
        return static_cast<TrayIcon*>(data)->Property(name);
      },
      nullptr,
      {}};
  g_autoptr(GDBusNodeInfo) node =
      g_dbus_node_info_new_for_xml(kInterface, nullptr);
  if (!node) return false;
  object_ = g_dbus_connection_register_object(bus_, "/StatusNotifierItem",
                                              node->interfaces[0], &callbacks,
                                              this, nullptr, nullptr);
  return object_ != 0;
}

GVariant* TrayIcon::Property(const char* name) const {
  if (g_str_equal(name, "Category"))
    return g_variant_new_string("ApplicationStatus");
  if (g_str_equal(name, "Id")) return g_variant_new_string(APPLICATION_ID);
  if (g_str_equal(name, "Title")) return g_variant_new_string("Transcriber");
  if (g_str_equal(name, "Status")) return g_variant_new_string("Active");
  if (g_str_equal(name, "WindowId")) return g_variant_new_int32(0);
  if (g_str_equal(name, "IconPixmap")) return g_variant_ref(pixmaps_);
  if (g_str_equal(name, "Menu")) return g_variant_new_object_path("/Menu");
  if (g_str_equal(name, "ItemIsMenu")) return g_variant_new_boolean(FALSE);
  if (g_str_equal(name, "ToolTip"))
    return g_variant_new("(sa(iiay)ss)", "", nullptr, "Transcriber", "");
  return g_variant_new_string("");
}

void TrayIcon::Activate(const char* method, GVariant* args) {
  if (g_str_equal(method, "Scroll")) return;
  if (g_str_equal(method, "ProvideXdgActivationToken")) {
    const char* token;
    g_variant_get(args, "(&s)", &token);
    if (strlen(token) <= 4096) {
      activation_ = token;
      activation_time_ = g_get_monotonic_time();
    }
    return;
  }
  menu_.Open();
}

// Panels may send the token before either Activate or a DBusMenu click.
// Consume it only when the main window actually needs to be presented.
std::string TrayIcon::TakeActivation() {
  if (g_get_monotonic_time() - activation_time_ > 5 * G_USEC_PER_SEC)
    activation_.clear();
  return std::exchange(activation_, std::string());
}
