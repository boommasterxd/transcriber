#pragma once

#include <functional>
#include <glib.h>

#include "wayland_copy.h"

struct wl_callback;
struct ext_data_control_offer_v1;

namespace paste {
// Only during a granted paste. KWin's initial offer is authoritative even
// when XWayland reports an empty clipboard. Bytes come from the portal.
class WaylandSelection {
 public:
  using Reply = std::function<void(bool)>;
  ~WaylandSelection();
  void Start(Reply reply, std::function<void()> changed);
  const std::optional<Targets>& formats() const { return formats_; }
  bool Current() const { return !stopped_ && initial_ && !publishing_; }
  void Verify(Reply reply);
  void Publishing() { publishing_ = true; }
  bool Temporary() const { return !stopped_ && temporary_; }
  void Restore(WaylandCopy& copy, Selection contents, Reply done);

 private:
  void Await(Reply reply);
  void Sync();
  void Bind();
  void Finish();
  void Lost();
  void BeginOffer(ext_data_control_offer_v1* offer);
  void Mime(const char* type);
  void Select(ext_data_control_offer_v1* offer, bool primary);
  void DropOffer();

  Reply reply_;
  std::function<void()> changed_;
  guint timer_ = 0;
  wl_callback* sync_ = nullptr;
  ext_data_control_manager_v1* manager_ = nullptr;
  ext_data_control_device_v1* device_ = nullptr;
  ext_data_control_offer_v1* offer_ = nullptr;
  Targets names_;
  std::optional<Targets> formats_;
  bool overflow_ = false;
  bool initial_ = false;
  bool publishing_ = false;
  bool temporary_ = false;
  bool stopped_ = false;
};
}  // namespace paste
