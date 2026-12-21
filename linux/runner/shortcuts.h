#pragma once

#include <flutter_linux/flutter_linux.h>

#include <functional>
#include <memory>
#include <string>

using HotkeyHandler = std::function<void(const std::string&, gint64)>;
using ShortcutsChanged = std::function<void(FlValue*)>;

class Portal;
class Shortcuts {
 public:
  Shortcuts(HotkeyHandler handler, ShortcutsChanged changed);
  ~Shortcuts();
  void Bind(FlMethodCall* call);
  void Configure(FlMethodCall* call);
  std::string TakeActivation();

 private:
  struct XGrab;
  std::unique_ptr<XGrab> x11_;
  std::shared_ptr<Portal> portal_;
};
