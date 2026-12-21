#pragma once

#include <windows.h>

#include <string>

// This icon exists only while "Keep running on close" is enabled.
class TrayIcon {
 public:
  explicit TrayIcon(HWND window);
  ~TrayIcon();
  TrayIcon(const TrayIcon&) = delete;
  TrayIcon& operator=(const TrayIcon&) = delete;

  enum class Action { kIgnore, kHandled, kOpen, kQuit };
  Action Message(UINT message, WPARAM wparam, LPARAM lparam);
  void Accent(int icon);
  void Configure(bool enabled, std::wstring open, std::wstring quit);
  bool Available() const { return installed_; }

 private:
  void Install();
  void Remove();
  Action Menu(POINT position) const;

  HWND window_;
  UINT taskbar_created_;
  int icon_;
  bool installed_ = false;
  bool modern_ = false;
  std::wstring open_;
  std::wstring quit_;
};
