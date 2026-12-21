#include "wayland_copy.h"

#include <unistd.h>

#include "ext-data-control-v1.h"
#include "portal_pipe.h"

namespace paste {
WaylandCopy::~WaylandCopy() { Clear(); }

void WaylandCopy::Clear() {
  if (source_) ext_data_control_source_v1_destroy(source_);
  source_ = nullptr;
  contents_.clear();
}

void WaylandCopy::Publish(ext_data_control_manager_v1* manager,
                          ext_data_control_device_v1* device,
                          Selection contents) {
  static const ext_data_control_source_v1_listener listener{
      [](void* data, ext_data_control_source_v1*, const char* type, int fd) {
        static_cast<WaylandCopy*>(data)->Send(type, fd);
      },
      [](void* data, ext_data_control_source_v1*) {
        static_cast<WaylandCopy*>(data)->Clear();
      }};
  Clear();
  contents_ = std::move(contents);
  source_ = ext_data_control_manager_v1_create_data_source(manager);
  ext_data_control_source_v1_add_listener(source_, &listener, this);
  for (const auto& entry : contents_)
    ext_data_control_source_v1_offer(source_, entry.first.c_str());
  ext_data_control_device_v1_set_selection(device, source_);
}

void WaylandCopy::Send(const char* type, int fd) {
  const auto found = contents_.find(type);
  if (found == contents_.end() || writers_ >= 4) {
    close(fd);
    return;
  }
  ++writers_;
  WriteCopy(fd, found->second, [weak = weak_from_this()](bool) {
    if (auto self = weak.lock()) --self->writers_;
  });
}
}  // namespace paste
