#pragma once

#include "clipboard_formats.h"

struct ext_data_control_device_v1;
struct ext_data_control_manager_v1;
struct ext_data_control_source_v1;

namespace paste {
// A restored selection is a normal Wayland clipboard source. It has no
// device, permission token, reader or listener for subsequent selections.
class WaylandCopy : public std::enable_shared_from_this<WaylandCopy> {
 public:
  ~WaylandCopy();
  void Publish(ext_data_control_manager_v1* manager,
               ext_data_control_device_v1* device, Selection contents);

 private:
  void Clear();
  void Send(const char* type, int fd);

  ext_data_control_source_v1* source_ = nullptr;
  Selection contents_;
  unsigned int writers_ = 0;
};
}  // namespace paste
