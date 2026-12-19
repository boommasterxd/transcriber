#pragma once

#include <windows.h>
#include <oleacc.h>
#include <wrl/client.h>

#include <string>

// Keep the window title generic. Only the visible client exposes the draft.
class PillAccessibility {
 public:
  void Update(HWND window, std::wstring description);
  void Clear(HWND window);

 private:
  Microsoft::WRL::ComPtr<IAccPropServices> properties_;
  std::wstring description_;
};
