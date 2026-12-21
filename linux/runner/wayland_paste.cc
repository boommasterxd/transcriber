#include "wayland_paste.h"

#include <gdk/gdkwayland.h>

#include <algorithm>
#include <utility>

#include "channel_values.h"
#include "wayland_copy.h"
#include "wayland_desktop.h"

namespace paste {
namespace {
constexpr char kRequest[] = "org.freedesktop.portal.Request";
constexpr char kSession[] = "org.freedesktop.portal.Session";
using Ticket = std::pair<std::weak_ptr<WaylandPaste>, guint64>;

// Older portals issue UUIDs. Current ones use D-Bus path elements.
bool ValidToken(const std::string& value) {
  if (value.empty() || value.size() > 256) return false;
  return g_uuid_string_is_valid(value.c_str()) ||
         std::all_of(value.begin(), value.end(), [](unsigned char ch) {
           return g_ascii_isalnum(ch) || ch == '_';
         });
}

void Answer(FlMethodCall* call, bool allowed) {
  g_autoptr(FlValue) result = fl_value_new_bool(allowed);
  Success(call, result);
}
}  // namespace

WaylandPaste::WaylandPaste(Lost lost, Renew renew, Clipboard::Prompt prompt)
    : lost_(std::move(lost)),
      renew_(std::move(renew)),
      prompt_(std::move(prompt)),
      copy_(IsKdeWayland() ? std::make_shared<WaylandCopy>() : nullptr) {}

void WaylandPaste::Decide(bool replace) {
  auto board = clipboard_;
  if (board) board->Decide(replace);
}

void WaylandPaste::Extend() {
  auto board = clipboard_;
  if (board) board->Extend();
}

void WaylandPaste::CancelPending() {
  if (pending_) return Close();
  if (Asking()) Decide(false);
}

void WaylandPaste::Remember(const std::string& token) {
  if (!Opening() && !Active() && ValidToken(token))
    token_ = token;
}

void WaylandPaste::Forget() {
  token_.clear();
  Close();
}

WaylandPaste::~WaylandPaste() { Close(); }

const char* WaylandPaste::Unavailable() const {
  if (Active()) return clipboard_->Unavailable();
  return token_.empty() ? "pasteRequired" : nullptr;
}

void WaylandPaste::Inspect(GtkWindow* parent) {
  auto board = clipboard_;
  if (Active()) board->Inspect(parent);
}

void WaylandPaste::Request(GtkWindow* parent, FlMethodCall* call) {
  if (Ready() || Opening()) return Answer(call, false);
  if (parent && !gtk_widget_get_mapped(GTK_WIDGET(parent)))
    return Answer(call, false);
  parent_ = parent;
  g_set_object(&request_, call);
  Open();
}

void WaylandPaste::Open() {
  Timeout(pending_ ? 45 : 120);
  const char* address = g_getenv("DBUS_SESSION_BUS_ADDRESS");
  if (!address || !*address) {
    bus_ = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
    if (!bus_) return Close();
    Subscribe();
    return Ask(Step::kCreate);
  }
  // The portal binds persistent grants to a desktop id. Register before
  // sending the first request, including for AppImages launched manually.
  const auto flags = static_cast<GDBusConnectionFlags>(
      G_DBUS_CONNECTION_FLAGS_AUTHENTICATION_CLIENT |
      G_DBUS_CONNECTION_FLAGS_MESSAGE_BUS_CONNECTION);
  g_dbus_connection_new_for_address(
      address, flags, nullptr, nullptr,
      [](GObject*, GAsyncResult* result, gpointer data) {
        std::unique_ptr<Ticket> ticket(static_cast<Ticket*>(data));
        g_autoptr(GDBusConnection) connection =
            g_dbus_connection_new_for_address_finish(result, nullptr);
        auto self = ticket->first.lock();
        if (!self || ticket->second != self->serial_) return;
        if (!connection) return self->Close();
        self->bus_ = g_steal_pointer(&connection);
        self->Subscribe();
        g_dbus_connection_call(
            self->bus_, kBus, kPath, "org.freedesktop.host.portal.Registry",
            "Register", g_variant_new("(sa{sv})", APPLICATION_ID, nullptr),
            nullptr, G_DBUS_CALL_FLAGS_NONE, 4000, nullptr,
            [](GObject* bus, GAsyncResult* result, gpointer data) {
              std::unique_ptr<Ticket> pending(static_cast<Ticket*>(data));
              g_autoptr(GVariant) registered = g_dbus_connection_call_finish(
                  G_DBUS_CONNECTION(bus), result, nullptr);
              auto host = pending->first.lock();
              if (host && pending->second == host->serial_)
                host->Ask(Step::kCreate);
            },
            ticket.release());
      },
      new Ticket(weak_from_this(), ++serial_));
}

void WaylandPaste::Timeout(guint seconds) {
  if (timer_) g_source_remove(timer_);
  timer_ = g_timeout_add_seconds(
      seconds,
      [](gpointer user) -> gboolean {
        auto* self = static_cast<WaylandPaste*>(user);
        self->timer_ = 0;
        self->Close();
        return G_SOURCE_REMOVE;
      },
      this);
}

void WaylandPaste::Subscribe() {
  const auto listen = [this](const char* interface, const char* member) {
    return g_dbus_connection_signal_subscribe(
        bus_, kBus, interface, member, nullptr, nullptr,
        G_DBUS_SIGNAL_FLAGS_NONE,
        [](GDBusConnection*, const char*, const char* path, const char*,
           const char* signal, GVariant* args, gpointer data) {
          static_cast<WaylandPaste*>(data)->Signal(path, signal, args);
        },
        this, nullptr);
  };
  response_ = listen(kRequest, "Response");
  closed_ = listen(kSession, "Closed");
  clips_ = listen(kClipboard, nullptr);
  watch_ = g_bus_watch_name_on_connection(
      bus_, kBus, G_BUS_NAME_WATCHER_FLAGS_AUTO_START, nullptr,
      [](GDBusConnection*, const char*, gpointer data) {
        static_cast<WaylandPaste*>(data)->Failed();
      },
      this, nullptr);
}

void WaylandPaste::Signal(const char* object, const char* type,
                          GVariant* args) {
  if (g_str_equal(type, "Closed") && session_ == object) return Failed();
  if (Opening() && path_ == object && g_str_equal(type, "Response") &&
      g_variant_is_of_type(args, G_VARIANT_TYPE("(ua{sv})"))) {
    guint status = 0;
    g_autoptr(GVariant) result = nullptr;
    g_variant_get(args, "(u@a{sv})", &status, &result);
    path_.clear();
    if (status != 0) return Close();
    return Response(result);
  }
  auto board = clipboard_;
  if (!board || !g_str_equal(object, kPath)) return;
  const char* path = nullptr;
  if (g_str_equal(type, "SelectionOwnerChanged") &&
      g_variant_is_of_type(args, G_VARIANT_TYPE("(oa{sv})"))) {
    g_autoptr(GVariant) values = nullptr;
    g_variant_get(args, "(&o@a{sv})", &path, &values);
    if (session_ == path) board->Changed(values);
  } else if (Active() && g_str_equal(type, "SelectionTransfer") &&
             g_variant_is_of_type(args, G_VARIANT_TYPE("(osu)"))) {
    const char* format = nullptr;
    guint serial;
    g_variant_get(args, "(&o&su)", &path, &format, &serial);
    if (session_ == path) board->Transfer(format, serial);
  }
}

void WaylandPaste::Ask(Step step) {
  step_ = step;
  ++serial_;
  const bool clipboard = step == Step::kClipboard;
  const auto token =
      "paste_" + std::to_string(g_random_int()) + "_" + std::to_string(serial_);
  GVariantBuilder opts;
  g_variant_builder_init(&opts, G_VARIANT_TYPE_VARDICT);
  if (!clipboard) {
    std::string sender = g_dbus_connection_get_unique_name(bus_) + 1;
    std::replace(sender.begin(), sender.end(), '.', '_');
    path_ = std::string(kPath) + "/request/" + sender + "/" + token;
    g_variant_builder_add(&opts, "{sv}", "handle_token",
                          g_variant_new_string(token.c_str()));
  }
  const char* method = nullptr;
  GVariant* args = nullptr;
  if (step == Step::kCreate) {
    method = "CreateSession";
    g_variant_builder_add(&opts, "{sv}", "session_handle_token",
                          g_variant_new_string(token.c_str()));
    args = g_variant_new("(a{sv})", &opts);
  } else if (step == Step::kStart) {
    method = "Start";
    args = g_variant_new("(osa{sv})", session_.c_str(), handle_.c_str(), &opts);
  } else {
    method = clipboard ? "RequestClipboard" : "SelectDevices";
    if (!clipboard) {
      // Device type 1 is keyboard only. Restore tokens are single-use.
      g_variant_builder_add(&opts, "{sv}", "persist_mode", g_variant_new_uint32(2));
      if (!token_.empty()) {
        g_variant_builder_add(&opts, "{sv}", "restore_token",
                              g_variant_new_string(token_.c_str()));
        token_.clear();
      }
      g_variant_builder_add(&opts, "{sv}", "types", g_variant_new_uint32(1));
    }
    args = g_variant_new("(oa{sv})", session_.c_str(), &opts);
  }
  g_dbus_connection_call(
      bus_, kBus, kPath, clipboard ? kClipboard : kRemote, method, args,
      clipboard ? G_VARIANT_TYPE_UNIT : G_VARIANT_TYPE("(o)"),
      G_DBUS_CALL_FLAGS_NONE, 8000, nullptr,
      [](GObject* bus, GAsyncResult* result, gpointer data) {
        std::unique_ptr<Ticket> ticket(static_cast<Ticket*>(data));
        auto self = ticket->first.lock();
        g_autoptr(GVariant) reply = g_dbus_connection_call_finish(
            G_DBUS_CONNECTION(bus), result, nullptr);
        if (!self || !self->Opening() || ticket->second != self->serial_) return;
        if (!reply) return self->Close();
        if (self->step_ == Step::kClipboard) return self->StartWithParent();
        const char* path = nullptr;
        g_variant_get(reply, "(&o)", &path);
        self->path_ = path;
      },
      new Ticket(weak_from_this(), serial_));
}

void WaylandPaste::StartWithParent() {
  if (!parent_) return Ask(Step::kStart);
  // GTK realizes the window before the first Flutter frame. Exporting its
  // surface without a toplevel role disconnects the Wayland client.
  if (!gtk_widget_get_mapped(GTK_WIDGET(parent_))) return Close();
  // Associate the portal prompt with our own settings window. The compositor
  // can keep the prompt on its monitor and return focus when it closes.
  auto* window = gtk_widget_get_window(GTK_WIDGET(parent_));
  if (window && GDK_IS_WAYLAND_WINDOW(window)) {
    auto* ticket = new Ticket(weak_from_this(), serial_);
    const auto exported = gdk_wayland_window_export_handle(
        window,
        [](GdkWindow*, const char* handle, gpointer data) {
          const auto* ticket = static_cast<Ticket*>(data);
          auto self = ticket->first.lock();
          if (!self || !self->Opening() || ticket->second != self->serial_ ||
              self->step_ != Step::kClipboard)
            return;
          if (handle && *handle) self->handle_ = std::string("wayland:") + handle;
          self->Ask(Step::kStart);
        },
        ticket, [](gpointer data) { delete static_cast<Ticket*>(data); });
    if (exported) {
      g_set_object(&exported_, window);
      return;
    }
    delete ticket;
  }
  Ask(Step::kStart);
}

void WaylandPaste::Response(GVariant* options) {
  if (step_ == Step::kCreate) {
    const char* path = nullptr;
    if (!g_variant_lookup(options, "session_handle", "&s", &path) ||
        !g_variant_is_object_path(path))
      return Close();
    session_ = path;
    return Ask(Step::kDevices);
  }
  if (step_ == Step::kDevices) {
    keyboard_ = std::make_shared<Keyboard>();
    clipboard_ = std::make_shared<Clipboard>(bus_, session_, keyboard_, copy_, prompt_);
    return Ask(Step::kClipboard);
  }
  Confirm(options);
}

void WaylandPaste::Confirm(GVariant* options) {
  guint32 devices = 0;
  gboolean clipboard = FALSE;
  g_variant_lookup(options, "devices", "u", &devices);
  g_variant_lookup(options, "clipboard_enabled", "b", &clipboard);
  g_autoptr(GVariant) streams =
      g_variant_lookup_value(options, "streams", nullptr);
  if (step_ != Step::kStart || devices != 1 || !clipboard ||
      (streams &&
       (!g_variant_is_container(streams) || g_variant_n_children(streams))))
    return Close();
  const char* token = nullptr;
  g_variant_lookup(options, "restore_token", "&s", &token);
  const std::string next = token && ValidToken(token) ? token : "";
  Timeout(8);
  keyboard_->Connect(bus_, session_,
                     [weak = weak_from_this(), serial = serial_, next](bool ok) {
    auto self = weak.lock();
    if (!self || serial != self->serial_) return;
    if (!ok) return self->Failed();
    if (!self->Opening()) return;
    self->token_ = next;
    if (self->pending_ && !next.empty()) self->renew_(next);
    if (self->request_ && !next.empty()) return self->Deliver();
    auto board = self->clipboard_;
    board->Discover([weak, serial] {
      auto current = weak.lock();
      if (current && current->serial_ == serial && current->Opening())
        current->KeyboardReady();
    });
  });
}

void WaylandPaste::KeyboardReady() {
  if (!pending_) return Deliver();
  // GNOME can report the browser frame as inactive for one event turn
  // when the new keyboard joins the seat. Let AT-SPI settle before
  // validating the pinned field. No clipboard data has been read yet.
  if (idle_) return;
  idle_ = g_timeout_add(32, [](gpointer data) -> gboolean {
    auto session = static_cast<WaylandPaste*>(data)->shared_from_this();
    session->idle_ = 0;
    session->Deliver();
    return G_SOURCE_REMOVE;
  }, this);
}

void WaylandPaste::Paste(const char* text, gint64 since, Clipboard::Check check,
                         Clipboard::Reply reply) {
  // A retiring session is still serving the previous clipboard. Never
  // interpret a late ownership signal as permission for another Ctrl+V.
  if (Opening() || idle_ || !Ready()) return reply(InsertResult::kNotSent);
  if (Active()) {
    auto board = clipboard_;
    board->Paste(text, since, std::move(check), std::move(reply));
    // A rejected focus check must not consume a temporary setup grant.
    if (board != clipboard_ || !board->Busy()) return;
    if (timer_) g_source_remove(timer_);
    timer_ = 0;
    Retire();
    return;
  }
  // Only open a portal for a verified destination. Clipboard::Paste checks
  // it again on entry, including when a session is already active.
  if (!check()) return reply(InsertResult::kNotSent);
  pending_ = [this, since, draft = std::string(text), check = std::move(check),
              reply = std::move(reply)](bool allowed) mutable {
    auto board = clipboard_;
    if (!allowed || !board) return reply(InsertResult::kNotSent);
    board->Paste(draft.c_str(), since, std::move(check), std::move(reply));
  };
  Open();
}

void WaylandPaste::Deliver() {
  // A saved setup needs no open session. Without persistence give the user
  // a bounded opportunity to return to the editor and paste once.
  const bool setup = request_ != nullptr;
  Settle(true);
  if (setup && !token_.empty()) return Close();
  if (!Active()) return;
  if (setup) {
    Timeout(120);
    return;
  }
  Retire();
}

void WaylandPaste::Retire() {
  if (idle_) return;
  idle_ = g_timeout_add(250, [](gpointer data) -> gboolean {
    auto* self = static_cast<WaylandPaste*>(data);
    if (self->clipboard_ && self->clipboard_->Busy()) return G_SOURCE_CONTINUE;
    self->idle_ = 0;
    self->Close();
    return G_SOURCE_REMOVE;
  }, this);
}

void WaylandPaste::Settle(bool allowed) {
  if (exported_ && !gdk_window_is_destroyed(exported_))
    gdk_wayland_window_unexport_handle(exported_);
  g_clear_object(&exported_);
  handle_.clear();
  if (timer_) g_source_remove(timer_);
  timer_ = 0;
  parent_ = nullptr;
  if (auto pending = std::exchange(pending_, {})) return pending(allowed);
  if (!request_) return;
  if (allowed && !token_.empty()) {
    g_autoptr(FlValue) result = fl_value_new_string(token_.c_str());
    Success(request_, result);
  } else {
    Answer(request_, allowed);
  }
  g_clear_object(&request_);
}

void WaylandPaste::Failed() {
  Forget();
}

void WaylandPaste::StopObject(const char* type, std::string& path) {
  if (path.empty()) return;
  g_dbus_connection_call(bus_, kBus, path.c_str(), type, "Close", nullptr,
                         nullptr, G_DBUS_CALL_FLAGS_NONE, 1500, nullptr,
                         nullptr, nullptr);
  path.clear();
}

void WaylandPaste::Close() {
  const bool notify = (Active() || pending_) && token_.empty();
  if (idle_) g_source_remove(idle_);
  idle_ = 0;
  ++serial_;
  if (auto board = std::exchange(clipboard_, {})) board->Revoke();
  keyboard_.reset();
  Settle(false);
  if (notify) lost_();
  if (!bus_) return;
  if (watch_) g_bus_unwatch_name(watch_);
  watch_ = 0;
  for (auto id : {response_, closed_, clips_})
    g_dbus_connection_signal_unsubscribe(bus_, id);
  StopObject(kRequest, path_);
  StopObject(kSession, session_);
  g_clear_object(&bus_);
}
}  // namespace paste
