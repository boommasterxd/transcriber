#include "wayland_selection.h"

#include "ext-data-control-v1.h"
#include "wayland_desktop.h"

#include <algorithm>
#include <cstring>
#include <utility>

namespace paste {
namespace {
using Device = ext_data_control_device_v1;
using Offer = ext_data_control_offer_v1;
using Manager = ext_data_control_manager_v1;
constexpr auto* kManager = &ext_data_control_manager_v1_interface;

// The server keeps registry resources until disconnect. Reuse one per GTK
// display. It knows only the global ID, never a seat, offer or clipboard.
struct Registry {
  wl_registry* globals;
  uint32_t manager = 0;
  ~Registry() { wl_registry_destroy(globals); }
};

Registry* Globals() {
  static constexpr char key[] = "transcriber-wayland-globals";
  auto* display = gdk_display_get_default();
  auto* found = static_cast<Registry*>(g_object_get_data(G_OBJECT(display), key));
  if (found) return found;
  static const wl_registry_listener listener{
      [](void* data, wl_registry*, uint32_t id, const char* type, uint32_t) {
        if (g_str_equal(type, kManager->name))
          static_cast<Registry*>(data)->manager = id;
      },
      [](void* data, wl_registry*, uint32_t id) {
        auto* registry = static_cast<Registry*>(data);
        if (id == registry->manager) registry->manager = 0;
      }};
  auto* wl = gdk_wayland_display_get_wl_display(display);
  auto* registry = new Registry{wl_display_get_registry(wl)};
  wl_registry_add_listener(registry->globals, &listener, registry);
  g_object_set_data_full(G_OBJECT(display), key, registry,
                         [](void* data) { delete static_cast<Registry*>(data); });
  return registry;
}
}  // namespace

WaylandSelection::~WaylandSelection() {
  if (timer_) g_source_remove(timer_);
  if (sync_) wl_callback_destroy(sync_);
  DropOffer();
  if (device_) ext_data_control_device_v1_destroy(device_);
  if (manager_) ext_data_control_manager_v1_destroy(manager_);
}

void WaylandSelection::Start(Reply reply, std::function<void()> changed) {
  if (!IsKdeWayland() || !gdk_wayland_display_query_registry(
                            gdk_display_get_default(), kManager->name)) {
    return reply(false);
  }
  changed_ = std::move(changed);
  Await(std::move(reply));
  if (Globals()->manager) return Bind();
  Sync();
}

void WaylandSelection::Await(Reply reply) {
  reply_ = std::move(reply);
  timer_ = g_timeout_add(500, [](gpointer data) -> gboolean {
    auto* self = static_cast<WaylandSelection*>(data);
    self->timer_ = 0;
    self->Lost();
    return G_SOURCE_REMOVE;
  }, this);
}

void WaylandSelection::Verify(Reply reply) {
  if (stopped_ || !device_ || sync_) return reply(false);
  Await(std::move(reply));
  Sync();
}

// GTK drives the default Wayland queue. Never block its main loop waiting
// for the registry or for KWin to send the device's initial selection.
void WaylandSelection::Sync() {
  static const wl_callback_listener done{
      [](void* data, wl_callback* callback, uint32_t) {
        auto* self = static_cast<WaylandSelection*>(data);
        wl_callback_destroy(callback);
        self->sync_ = nullptr;
        if (self->manager_ || self->stopped_) return self->Finish();
        self->Bind();
      }};
  auto* wl = gdk_wayland_display_get_wl_display(gdk_display_get_default());
  sync_ = wl_display_sync(wl);
  wl_callback_add_listener(sync_, &done, this);
}

void WaylandSelection::Bind() {
  static const ext_data_control_device_v1_listener listener{
      [](void* data, Device*, Offer* id) {
        static_cast<WaylandSelection*>(data)->BeginOffer(id);
      },
      [](void* data, Device*, Offer* id) {
        static_cast<WaylandSelection*>(data)->Select(id, false);
      },
      [](void* data, Device*) { static_cast<WaylandSelection*>(data)->Lost(); },
      [](void* data, Device*, Offer* id) {
        static_cast<WaylandSelection*>(data)->Select(id, true);
      }};
  auto* registry = Globals();
  auto* seat = gdk_display_get_default_seat(gdk_display_get_default());
  if (!registry->manager || !seat) return Finish();
  manager_ = static_cast<Manager*>(
      wl_registry_bind(registry->globals, registry->manager, kManager, 1));
  device_ = ext_data_control_manager_v1_get_data_device(
      manager_, gdk_wayland_seat_get_wl_seat(seat));
  ext_data_control_device_v1_add_listener(device_, &listener, this);
  Sync();
}

void WaylandSelection::BeginOffer(Offer* offer) {
  static const ext_data_control_offer_v1_listener listener{
      [](void* data, Offer*, const char* type) {
        static_cast<WaylandSelection*>(data)->Mime(type);
      }};
  if (offer_) stopped_ = true;
  DropOffer();
  offer_ = offer;
  ext_data_control_offer_v1_add_listener(offer_, &listener, this);
}

void WaylandSelection::Mime(const char* type) {
  if (names_.size() == kMaxTypes || !type || strnlen(type, 129) > 128) {
    overflow_ = true;
    return;
  }
  names_.emplace_back(type);
}

void WaylandSelection::Select(Offer* offer, bool primary) {
  // The protocol identifies the destination only after the format events.
  // Never use the primary selection. Only selection(NULL) proves emptiness.
  if (offer != offer_ || stopped_) return Lost();
  if (primary) return DropOffer();
  if (!initial_) {
    initial_ = true;
    std::vector<const char*> types;
    for (const auto& name : names_) types.push_back(name.c_str());
    if (!overflow_ && (!offer || !types.empty()))
      formats_ = Plan(types.data(), types.size());
  } else if (publishing_ && !temporary_ && offer && !overflow_ &&
             std::find(names_.begin(), names_.end(), kSecret) != names_.end() &&
             std::any_of(names_.begin(), names_.end(), Plain)) {
    // The portal also has to confirm ownership before any key is sent.
    temporary_ = true;
  } else {
    return Lost();
  }
  DropOffer();
}

void WaylandSelection::DropOffer() {
  if (offer_) ext_data_control_offer_v1_destroy(offer_);
  offer_ = nullptr;
  names_.clear();
  overflow_ = false;
}

void WaylandSelection::Lost() {
  stopped_ = true;
  DropOffer();
  if (reply_) return Finish();
  if (auto changed = std::exchange(changed_, {})) changed();
}

void WaylandSelection::Finish() {
  if (timer_) g_source_remove(timer_);
  timer_ = 0;
  if (auto reply = std::exchange(reply_, {}))
    reply(!stopped_ && !offer_ && initial_);
}

void WaylandSelection::Restore(WaylandCopy& copy, Selection contents, Reply done) {
  if (!Temporary() || contents.empty()) return done(false);
  // Stop observing before our own handoff. Flush it through KWin before the
  // session can close, even if the portal's owner-changed signal is late.
  copy.Publish(manager_, device_, std::move(contents));
  changed_ = {};
  ext_data_control_device_v1_destroy(device_);
  device_ = nullptr;
  Await(std::move(done));
  Sync();
}
}  // namespace paste
