#pragma once

#include <string_view>
#include <utility>

// Keep a hold and its release together even if the user switches windows
// or leaves the shortcut editor before lifting the key.
class ShortcutCapture {
 public:
  void SetEditing(bool value) { editing_ = value; }

  bool Captures(std::string_view action, bool foreground) {
    if (action == "release") return std::exchange(captured_press_, false);
    const bool capture = editing_ && foreground;
    if (action == "press") captured_press_ = capture;
    return capture;
  }

 private:
  bool editing_ = false;
  bool captured_press_ = false;
};
