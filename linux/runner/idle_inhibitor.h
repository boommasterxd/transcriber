#pragma once

#include <gio/gio.h>

#include <memory>

class IdleInhibitor : public std::enable_shared_from_this<IdleInhibitor> {
 public:
  static std::shared_ptr<IdleInhibitor> Acquire();
  ~IdleInhibitor();

 private:
  void Request();
  GDBusConnection* bus_ = nullptr;
  unsigned int service_ = 0;
};
