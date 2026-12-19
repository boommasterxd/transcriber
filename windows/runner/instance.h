#pragma once

#include <windows.h>

#include <string>
#include <vector>

inline constexpr wchar_t kWindowClassName[] = L"Transcriber.Desktop.1";

// Forward only audio-file paths to this user's existing application window.
class Instance {
 public:
  Instance();
  ~Instance();
  bool primary() const { return primary_; }
  bool Forward(const std::vector<std::string>& paths);
  void Ready();
  static bool Receive(WPARAM sender, LPARAM data, std::string* path);

 private:
  HANDLE lock_ = nullptr;
  HANDLE ready_ = nullptr;
  bool primary_ = false;
};
