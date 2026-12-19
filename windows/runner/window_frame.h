#pragma once

#include <flutter/method_channel.h>
#include <windows.h>

#include <optional>

#include "channel_values.h"

// The main window keeps its native resize and snap behavior. Flutter paints
// its caption buttons and reports the maximize target in logical pixels.
class WindowFrame {
 public:
  WindowFrame(HWND window, HWND view, flutter::BinaryMessenger* messenger);
  ~WindowFrame();
  WindowFrame(const WindowFrame&) = delete;
  WindowFrame& operator=(const WindowFrame&) = delete;

  std::optional<LRESULT> Message(UINT message, WPARAM wparam, LPARAM lparam);

 private:
  static LRESULT CALLBACK ViewProc(HWND view, UINT message, WPARAM wparam,
                                   LPARAM lparam, UINT_PTR id, DWORD_PTR data);
  LRESULT HitTest(LPARAM position) const;
  void Call(const flutter::MethodCall<Value>& call,
            flutter::MethodResult<Value>& result);
  void Configure(const Value* arguments);
  void ApplyOutline() const;
  void NotifyState();
  void Caption(UINT message) const;

  HWND window_;
  HWND view_;
  flutter::MethodChannel<Value> channel_;
  bool maximized_;
  COLORREF outline_ = 0xffffffff;  // DWMWA_COLOR_DEFAULT until Flutter is ready.
  double right_ = 0;
  double top_ = 0;
  double size_ = 0;
};
