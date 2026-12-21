#pragma once

#include <windows.h>

#include <memory>
#include <string>

class Share {
 public:
  explicit Share(HWND window);
  ~Share();
  bool Show(std::wstring text, std::wstring title);
  bool Message(UINT message, WPARAM wparam);

 private:
  class Session;
  HWND window_;
  std::unique_ptr<Session> session_;
};
