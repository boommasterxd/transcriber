#include "window_frame.h"

#include <commctrl.h>
#include <dwmapi.h>
#include <flutter/standard_method_codec.h>
#include <windowsx.h>

namespace {
constexpr UINT_PTR kFrameId = 1;

bool ReducedMotion() {
  BOOL enabled = TRUE;
  return SystemParametersInfoW(SPI_GETCLIENTAREAANIMATION, 0, &enabled, 0) &&
         !enabled;
}

POINT ScreenPoint(LPARAM position) {
  return POINT{GET_X_LPARAM(position), GET_Y_LPARAM(position)};
}

LRESULT BorderHit(const RECT& bounds, POINT point, UINT dpi) {
  const int padding = GetSystemMetricsForDpi(SM_CXPADDEDBORDER, dpi);
  const int x = GetSystemMetricsForDpi(SM_CXSIZEFRAME, dpi) + padding;
  const int y = GetSystemMetricsForDpi(SM_CYSIZEFRAME, dpi) + padding;
  const bool left = point.x < x;
  const bool right = point.x >= bounds.right - x;
  if (point.y < y) return left ? HTTOPLEFT : right ? HTTOPRIGHT : HTTOP;
  if (point.y >= bounds.bottom - y)
    return left ? HTBOTTOMLEFT : right ? HTBOTTOMRIGHT : HTBOTTOM;
  return left ? HTLEFT : right ? HTRIGHT : HTCLIENT;
}
}  // namespace

WindowFrame::WindowFrame(HWND window, HWND view,
                         flutter::BinaryMessenger* messenger)
    : window_(window),
      view_(view),
      channel_(messenger, "app/window",
               &flutter::StandardMethodCodec::GetInstance()),
      maximized_(IsZoomed(window) != FALSE) {
  // Windows 11 rounds all four corners and removes them when snapped or
  // maximized. Older SDKs do not define the Windows 11 attribute names.
  constexpr DWORD kCornerPreference = 33;
  const DWORD round = 2;
  DwmSetWindowAttribute(window_, kCornerPreference, &round, sizeof(round));
  channel_.SetMethodCallHandler(
      [this](const auto& call, auto result) { Call(call, *result); });
  SetWindowSubclass(view_, ViewProc, kFrameId,
                    reinterpret_cast<DWORD_PTR>(this));
}

WindowFrame::~WindowFrame() {
  channel_.SetMethodCallHandler(nullptr);
  RemoveWindowSubclass(view_, ViewProc, kFrameId);
}

LRESULT CALLBACK WindowFrame::ViewProc(HWND view, UINT message, WPARAM wparam,
                                       LPARAM lparam, UINT_PTR id,
                                       DWORD_PTR data) {
  // Flutter fills the entire client area with a child HWND. Let the parent
  // handle the resize border and expose the maximize target to Windows 11.
  if (message == WM_NCHITTEST &&
      reinterpret_cast<WindowFrame*>(data)->HitTest(lparam) != HTCLIENT)
    return HTTRANSPARENT;
  if (message == WM_NCDESTROY) RemoveWindowSubclass(view, ViewProc, id);
  return DefSubclassProc(view, message, wparam, lparam);
}

LRESULT WindowFrame::HitTest(LPARAM position) const {
  auto point = ScreenPoint(position);
  RECT bounds{};
  if (!ScreenToClient(window_, &point) || !GetClientRect(window_, &bounds))
    return HTCLIENT;
  const UINT dpi = GetDpiForWindow(window_);
  if (!IsZoomed(window_)) {
    const auto hit = BorderHit(bounds, point, dpi);
    if (hit != HTCLIENT) return hit;
  }
  const double scale = dpi / 96.0;
  const double x = bounds.right - point.x;
  if (x > right_ * scale && x <= (right_ + size_) * scale &&
      point.y >= top_ * scale && point.y < (top_ + size_) * scale)
    return HTMAXBUTTON;
  return HTCLIENT;
}

void WindowFrame::Configure(const Value* arguments) {
  const auto* map = arguments ? std::get_if<Map>(arguments) : nullptr;
  if (!map) return;
  const auto outline = ColorValue(*map, "outline");
  if (outline_ != outline) {
    outline_ = outline;
    ApplyOutline();
  }
  const auto right = Read<double>(Field(*map, "right"));
  const auto top = Read<double>(Field(*map, "top"));
  const auto size = Read<double>(Field(*map, "size"));
  if (right >= 0 && right <= 256 && top >= 0 && top <= 64 && size > 0 &&
      size <= 96) {
    right_ = right;
    top_ = top;
    size_ = size;
  }
}

void WindowFrame::ApplyOutline() const {
  // Let DWM follow the system corner shape at each DPI and snap position.
  constexpr DWORD kBorderColor = 34;
  constexpr COLORREF kNoBorder = 0xfffffffe;
  const COLORREF color = maximized_ ? kNoBorder : outline_;
  DwmSetWindowAttribute(window_, kBorderColor, &color, sizeof(color));
}

void WindowFrame::NotifyState() {
  const bool maximized = IsZoomed(window_) != FALSE;
  if (maximized_ == maximized) return;
  maximized_ = maximized;
  ApplyOutline();
  channel_.InvokeMethod("maximized", std::make_unique<Value>(maximized));
}

void WindowFrame::Caption(UINT message) const {
  POINT cursor{};
  if (!GetCursorPos(&cursor)) return;
  ReleaseCapture();
  PostMessageW(window_, message, HTCAPTION, MAKELPARAM(cursor.x, cursor.y));
}

void WindowFrame::Call(const flutter::MethodCall<Value>& call,
                       flutter::MethodResult<Value>& result) {
  const auto& method = call.method_name();
  if (method == "reducedMotion") return result.Success(Value(ReducedMotion()));
  if (method == "configure") {
    Configure(call.arguments());
    return result.Success(Value(IsZoomed(window_) != FALSE));
  }
  if (method == "drag") {
    Caption(WM_NCLBUTTONDOWN);
  } else if (method == "menu") {
    Caption(WM_NCRBUTTONUP);
  } else if (method == "toggle") {
    const auto action = IsZoomed(window_) ? SC_RESTORE : SC_MAXIMIZE;
    PostMessageW(window_, WM_SYSCOMMAND, action, 0);
  } else if (method == "minimize") {
    PostMessageW(window_, WM_SYSCOMMAND, SC_MINIMIZE, 0);
  } else if (method == "close") {
    PostMessageW(window_, WM_CLOSE, 0, 0);
  } else {
    return result.NotImplemented();
  }
  result.Success();
}

std::optional<LRESULT> WindowFrame::Message(UINT message, WPARAM wparam,
                                            LPARAM lparam) {
  if (message == WM_SETTINGCHANGE)
    channel_.InvokeMethod("reducedMotion", std::make_unique<Value>(ReducedMotion()));
  if (message == WM_SIZE && wparam != SIZE_MINIMIZED) NotifyState();
  if (message == WM_NCHITTEST) return HitTest(lparam);
  if (wparam != HTMAXBUTTON) return std::nullopt;

  // Preserve Flutter's hover, press, capture and release handling. The
  // default non-client click would also maximize and undo the first action.
  if (message == WM_NCMOUSEMOVE || message == WM_NCLBUTTONDOWN) {
    auto point = ScreenPoint(lparam);
    ScreenToClient(view_, &point);
    const bool down = message == WM_NCLBUTTONDOWN;
    SendMessageW(view_, down ? WM_LBUTTONDOWN : WM_MOUSEMOVE,
                 down ? MK_LBUTTON : 0, MAKELPARAM(point.x, point.y));
    if (down) return 0;
  }
  return std::nullopt;
}
