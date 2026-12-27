#pragma once

#include <windows.h>

#include <cwchar>
#include <string_view>

namespace editor_control {
inline bool NativeEdit(const wchar_t* name) {
  // WinForms subclasses the system controls. Its TextBox may expose only
  // ValuePattern through UIA, but still supports the native Edit messages.
  constexpr std::wstring_view prefix = L"WindowsForms10.";
  constexpr std::wstring_view suffix = L".app.";
  const bool forms = _wcsnicmp(name, prefix.data(), prefix.size()) == 0;
  if (forms) name += prefix.size();
  for (const auto* type : {L"Edit", L"RichEdit20W", L"RICHEDIT50W",
                           L"RichEditD2D", L"RichEditD2DPT"}) {
    const auto length = std::wcslen(type);
    if (_wcsnicmp(name, type, length) != 0) continue;
    const auto* rest = name + length;
    if (!forms && !*rest) return true;
    if (forms && !_wcsnicmp(rest, suffix.data(), suffix.size()) &&
        rest[suffix.size()])
      return true;
  }
  return false;
}

inline bool BrowserHost(HWND hwnd) {
  wchar_t name[64] = {};
  if (!GetClassNameW(hwnd, name, 64)) return false;
  return !_wcsicmp(name, L"Chrome_WidgetWin_1") ||
         !_wcsicmp(name, L"MozillaWindowClass");
}
}  // namespace editor_control
