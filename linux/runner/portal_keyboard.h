#pragma once

#include <gio/gio.h>
#include <libei.h>

#include <functional>
#include <memory>
#include <string>

namespace paste {
// Sender only. Bind the keyboard capability of the consented session and
// expose a single operation. Never create an input receiver.
class Keyboard : public std::enable_shared_from_this<Keyboard> {
 public:
  using Status = std::function<void(bool)>;
  ~Keyboard();
  void Connect(GDBusConnection* bus, const std::string& session, Status status);
  bool Paste();

 private:
  void Open(int socket);
  void Event(ei_event* event);
  bool Dispatch();

  Status status_;
  ei* sender_ = nullptr;
  ei_device* device_ = nullptr;
  guint source_ = 0;
  bool connected_ = false;
  uint32_t sequence_ = 0;
  uint32_t group_ = 0;
  bool modifiers_ = false;
};
}  // namespace paste
