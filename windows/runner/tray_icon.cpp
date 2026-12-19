#include "tray_icon.h"

#include <shellapi.h>
#include <windowsx.h>

#include <utility>

#include "resource.h"

namespace {
constexpr UINT kNotify = WM_APP + 42;
constexpr UINT kOpen = 1;
constexpr UINT kQuit = 2;

NOTIFYICONDATAW Notification(HWND window) {
  NOTIFYICONDATAW item{};
  item.cbSize = sizeof(item);
  item.hWnd = window;
  item.uID = IDI_APP_ICON;
  return item;
}

POINT MenuPosition(bool modern, WPARAM coordinates) {
  POINT point{GET_X_LPARAM(coordinates), GET_Y_LPARAM(coordinates)};
  if (!modern || (point.x == -1 && point.y == -1)) GetCursorPos(&point);
  return point;
}
}  // namespace

TrayIcon::TrayIcon(HWND window)
    : window_(window),
      taskbar_created_(RegisterWindowMessageW(L"TaskbarCreated")),
      icon_(IDI_APP_ICON) {}

TrayIcon::~TrayIcon() { Remove(); }

void TrayIcon::Accent(int icon) {
  if (icon == icon_) return;
  icon_ = icon;
  for (int kind : {ICON_SMALL, ICON_BIG}) {
    const auto image = LoadIconW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(icon));
    if (image) SendMessageW(window_, WM_SETICON, kind, reinterpret_cast<LPARAM>(image));
  }
  if (!installed_) return;
  auto item = Notification(window_);
  item.uFlags = NIF_ICON;
  item.hIcon = LoadIconW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(icon));
  if (item.hIcon) Shell_NotifyIconW(NIM_MODIFY, &item);
}

void TrayIcon::Configure(bool enabled, std::wstring open, std::wstring quit) {
  open_ = enabled ? std::move(open) : std::wstring();
  quit_ = enabled ? std::move(quit) : std::wstring();
  if (open_.empty() || quit_.empty()) {
    Remove();
  } else if (!installed_) {
    Install();
  }
}

void TrayIcon::Install() {
  auto item = Notification(window_);
  item.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP | NIF_SHOWTIP;
  item.uCallbackMessage = kNotify;
  lstrcpynW(item.szTip, L"Transcriber", ARRAYSIZE(item.szTip));
  const auto dpi = GetDpiForWindow(window_);
  item.hIcon = static_cast<HICON>(
      LoadImageW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(icon_),
                 IMAGE_ICON, GetSystemMetricsForDpi(SM_CXSMICON, dpi),
                 GetSystemMetricsForDpi(SM_CYSMICON, dpi), LR_DEFAULTCOLOR));
  if (!item.hIcon) return;
  installed_ = Shell_NotifyIconW(NIM_ADD, &item) != FALSE;
  DestroyIcon(item.hIcon);
  if (!installed_) return;
  item.uVersion = NOTIFYICON_VERSION_4;
  modern_ = Shell_NotifyIconW(NIM_SETVERSION, &item) != FALSE;
}

void TrayIcon::Remove() {
  if (!installed_) return;
  auto item = Notification(window_);
  Shell_NotifyIconW(NIM_DELETE, &item);
  installed_ = false;
}

TrayIcon::Action TrayIcon::Menu(POINT position) const {
  auto menu = CreatePopupMenu();
  if (!menu) return Action::kOpen;
  AppendMenuW(menu, MF_STRING, kOpen, open_.c_str());
  AppendMenuW(menu, MF_STRING, kQuit, quit_.c_str());
  SetMenuDefaultItem(menu, kOpen, FALSE);
  // A notification-area window must be foreground for outside clicks to
  // dismiss its menu. Finish the modal menu before executing either action.
  const HWND window = window_;
  SetForegroundWindow(window);
  const auto command =
      TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_NONOTIFY,
                     position.x, position.y, 0, window, nullptr);
  DestroyMenu(menu);
  PostMessageW(window, WM_NULL, 0, 0);
  if (command == kQuit) return Action::kQuit;
  if (command == kOpen) return Action::kOpen;
  auto item = Notification(window);
  Shell_NotifyIconW(NIM_SETFOCUS, &item);
  return Action::kHandled;
}

TrayIcon::Action TrayIcon::Message(UINT message, WPARAM wparam, LPARAM lparam) {
  if (taskbar_created_ && message == taskbar_created_ && !open_.empty()) {
    // Explorer has restarted. Never strand a hidden app without its icon.
    Remove();
    Install();
    if (!installed_ && !IsWindowVisible(window_))
      ShowWindow(window_, SW_SHOWMINNOACTIVE);
    return Action::kHandled;
  }
  if (message != kNotify || !installed_) return Action::kIgnore;
  const auto event = LOWORD(lparam);
  if (event == NIN_SELECT || event == NIN_KEYSELECT ||
      (!modern_ && event == WM_LBUTTONUP)) {
    return Action::kOpen;
  }
  if (event == WM_CONTEXTMENU || (!modern_ && event == WM_RBUTTONUP)) {
    return Menu(MenuPosition(modern_, wparam));
  }
  return Action::kHandled;
}
