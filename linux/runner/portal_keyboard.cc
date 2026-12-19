#include "portal_keyboard.h"

#include <gdk/gdk.h>
#include <glib-unix.h>
#include <unistd.h>

#include <utility>

#include "portal_pipe.h"

namespace paste {
namespace {
// GDK exposes the same Wayland seat keymap as XKB keycodes. EI expects
// evdev values. Only use unshifted symbols in the active layout.
guint Code(guint symbol, uint32_t group) {
  g_autofree GdkKeymapKey* entries = nullptr;
  gint count = 0;
  auto* map = gdk_keymap_get_for_display(gdk_display_get_default());
  if (!gdk_keymap_get_entries_for_keyval(map, symbol, &entries, &count))
    return 0;
  for (int i = 0; i < count; ++i) {
    const auto& key = entries[i];
    if (key.level != 0 || key.keycode <= 8) continue;
    if (static_cast<uint32_t>(key.group) == group ||
        symbol == GDK_KEY_Control_L)
      return key.keycode - 8;
  }
  return 0;
}

int Socket(GDBusConnection* bus, GAsyncResult* result) {
  g_autoptr(GUnixFDList) files = nullptr;
  g_autoptr(GVariant) value = g_dbus_connection_call_with_unix_fd_list_finish(
      bus, &files, result, nullptr);
  if (!files || !value) return -1;
  int i = -1;
  g_variant_get(value, "(h)", &i);
  if (i < 0 || i >= g_unix_fd_list_get_length(files)) return -1;
  return g_unix_fd_list_get(files, i, nullptr);
}
}  // namespace

Keyboard::~Keyboard() {
  if (source_) g_source_remove(source_);
  if (device_) ei_device_unref(device_);
  if (sender_) ei_unref(sender_);
}

void Keyboard::Connect(GDBusConnection* bus, const std::string& session,
                       Status status) {
  status_ = std::move(status);
  using Weak = std::weak_ptr<Keyboard>;
  g_dbus_connection_call_with_unix_fd_list(
      bus, kBus, kPath, kRemote, "ConnectToEIS",
      g_variant_new("(oa{sv})", session.c_str(), nullptr),
      G_VARIANT_TYPE("(h)"), G_DBUS_CALL_FLAGS_NONE, 4000, nullptr, nullptr,
      [](GObject* bus, GAsyncResult* result, gpointer data) {
        std::unique_ptr<Weak> weak(static_cast<Weak*>(data));
        if (auto self = weak->lock())
          self->Open(Socket(G_DBUS_CONNECTION(bus), result));
      },
      new Weak(weak_from_this()));
}

void Keyboard::Open(int socket) {
  if (socket < 0) return status_(false);
  sender_ = ei_new_sender(nullptr);
  if (!sender_) {
    close(socket);
    return status_(false);
  }
  ei_configure_name(sender_, "Transcriber");
  if (ei_setup_backend_fd(sender_, socket) != 0) return status_(false);
  connected_ = true;
  source_ = g_unix_fd_add(
      ei_get_fd(sender_),
      static_cast<GIOCondition>(G_IO_IN | G_IO_HUP | G_IO_ERR),
      [](gint, GIOCondition status, gpointer data) -> gboolean {
        auto self = static_cast<Keyboard*>(data)->shared_from_this();
        if (!(status & (G_IO_HUP | G_IO_ERR)) && self->Dispatch())
          return G_SOURCE_CONTINUE;
        self->source_ = 0;
        self->status_(false);
        return G_SOURCE_REMOVE;
      },
      this);
}

bool Keyboard::Dispatch() {
  ei_dispatch(sender_);
  while (ei_event* event = ei_get_event(sender_)) {
    Event(event);
    ei_event_unref(event);
  }
  return connected_;
}

void Keyboard::Event(ei_event* event) {
  switch (ei_event_get_type(event)) {
    case EI_EVENT_DISCONNECT:
      connected_ = false;
      break;
    case EI_EVENT_SEAT_ADDED: {
      auto* seat = ei_event_get_seat(event);
      if (ei_seat_has_capability(seat, EI_DEVICE_CAP_KEYBOARD))
        ei_seat_bind_capabilities(seat, EI_DEVICE_CAP_KEYBOARD, nullptr);
      break;
    }
    case EI_EVENT_DEVICE_RESUMED: {
      auto* device = ei_event_get_device(event);
      if (device_ || !ei_device_has_capability(device, EI_DEVICE_CAP_KEYBOARD))
        break;
      device_ = ei_device_ref(device);
      status_(true);
      break;
    }
    case EI_EVENT_DEVICE_PAUSED:
    case EI_EVENT_DEVICE_REMOVED:
      if (device_ && ei_event_get_device(event) == device_) {
        device_ = ei_device_unref(device_);
        connected_ = false;
      }
      break;
    case EI_EVENT_KEYBOARD_MODIFIERS:
      group_ = ei_event_keyboard_get_xkb_group(event);
      modifiers_ = ei_event_keyboard_get_xkb_mods_depressed(event) ||
                   ei_event_keyboard_get_xkb_mods_latched(event);
      break;
    default:
      break;
  }
}

bool Keyboard::Paste() {
  const auto control = Code(GDK_KEY_Control_L, group_);
  const auto letter = Code(GDK_KEY_v, group_);
  if (!device_ || !control || !letter || modifiers_) return false;
  // Keep the entire sequence ordered on the same connection. Separate
  // portal requests can deliver V before Control.
  ei_device_start_emulating(device_, ++sequence_);
  for (auto key : {std::pair{control, true},
                   {letter, true},
                   {letter, false},
                   {control, false}}) {
    ei_device_keyboard_key(device_, key.first, key.second);
    ei_device_frame(device_, ei_now(sender_));
  }
  ei_device_stop_emulating(device_);
  ei_dispatch(sender_);
  return true;
}
}  // namespace paste
