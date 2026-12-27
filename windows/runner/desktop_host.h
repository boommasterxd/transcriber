#pragma once

#include <flutter/method_channel.h>
#include <windows.h>

#include <optional>
#include <vector>

#include "channel_values.h"
#include "editor.h"
#include "overlay.h"
#include "pill_click.h"
#include "share.h"
#include "shortcut_capture.h"
#include "shortcuts.h"
#include "tray_icon.h"

class DesktopHost {
 public:
  DesktopHost(HWND window, flutter::BinaryMessenger* messenger,
              std::vector<std::string> files);
  ~DesktopHost();
  bool LoginLaunch() const { return login_launch_; }
  std::optional<LRESULT> Message(UINT message, WPARAM wparam, LPARAM lparam);

 private:
  using Result = flutter::MethodResult<Value>;
  void Call(const flutter::MethodCall<Value>& call,
            std::unique_ptr<Result> result);
  void Ready(Result& result);
  void Quit(Result& result);
  void Configure(const Map& args);
  void Present(const Map& args);
  void LaunchAction(const std::string& method, const Value* input,
                    Result& result);
  void CallWindow(const std::string& method, const Value* input,
                  const Map* args, Result& result);
  void Bind(const Map& args, Result& result);
  void Edit(const std::string& method, const Value* input,
            std::shared_ptr<Result> result);
  void Event(const std::string& method, Value value = Value());
  void Activate(const std::string& action, int elapsed = 0);
  void DictationShortcut(const std::string& action);
  void Open(const std::string& path);
  void Restore();

  HWND window_;
  bool login_launch_ = false;
  bool ready_ = false;
  bool recording_ = false;
  bool automatic_ = false;
  bool visible_ = false;
  bool dictating_ = false;
  bool keeping_screen_on_ = false;
  bool waiting_ = false;
  bool clipboard_ = false;
  bool background_ = false;
  ShortcutCapture capture_;
  PillClick pill_click_;
  bool quitting_ = false;
  std::vector<std::string> files_;
  flutter::MethodChannel<Value> channel_;
  Editor editor_;
  Overlay overlay_;
  Share share_;
  Shortcuts keys_;
  TrayIcon tray_;
};
