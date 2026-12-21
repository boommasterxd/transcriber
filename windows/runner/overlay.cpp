#include "overlay.h"

#include <commctrl.h>
#include <windowsx.h>

#include <algorithm>
#include <utility>

namespace {
constexpr wchar_t kPillClass[] = L"Transcriber.RecordingPill";
constexpr UINT_PTR kMotion = 1;
constexpr UINT_PTR kGlyph = 0x5448;

// Repaint just the button, even when the waveform is idle or paused.
void Hover(HWND button, PillPainter& painter, UINT message) {
  const int index = GetDlgCtrlID(button) - 1;
  if (index < 0 || index >= static_cast<int>(painter.hover.size())) return;
  auto& value = painter.hover[index];
  const auto now = GetTickCount64() / 1000.;
  if (!IsWindowEnabled(button) || !IsWindowVisible(button)) {
    value = {};
    KillTimer(button, kGlyph);
    return;
  }
  if (message == WM_TIMER) {
    value.Step(now);
    InvalidateRect(button, nullptr, FALSE);
    if (!value.Moving()) KillTimer(button, kGlyph);
    return;
  }
  const bool inside = message == WM_MOUSEMOVE;
  if (inside == value.Target()) return;
  if (inside) {
    TRACKMOUSEEVENT track{sizeof(TRACKMOUSEEVENT), TME_LEAVE, button, 0};
    if (!TrackMouseEvent(&track)) return;
  }
  const bool instant = painter.reduced || !SetTimer(button, kGlyph, 16, nullptr);
  value.Set(inside, now, instant);
  if (instant) KillTimer(button, kGlyph);
  InvalidateRect(button, nullptr, FALSE);
}

bool ButtonMotion(HWND button, UINT message, WPARAM wparam, DWORD_PTR data) {
  if (message == WM_MOUSEMOVE || message == WM_MOUSELEAVE ||
      (message == WM_ENABLE && !wparam) || (message == WM_SHOWWINDOW && !wparam) ||
      (message == WM_TIMER && wparam == kGlyph)) {
    Hover(button, *reinterpret_cast<PillPainter*>(data), message);
    if (message == WM_TIMER) return true;
  }
  if (message == WM_MOUSEMOVE && GetCapture() == button)
    InvalidateRect(button, nullptr, FALSE);
  return false;
}

// Standard buttons expose names and Invoke to assistive technology. Handle
// their mouse gesture without the normal SetFocus on button-down.
LRESULT CALLBACK ButtonProc(HWND button, UINT message, WPARAM wparam,
                            LPARAM lparam, UINT_PTR, DWORD_PTR data) {
  if (ButtonMotion(button, message, wparam, data)) return 0;
  switch (message) {
    case WM_MOUSEACTIVATE:
      return MA_NOACTIVATE;
    case WM_LBUTTONDOWN: {
      const auto& painter = *reinterpret_cast<PillPainter*>(data);
      const auto id = static_cast<PillButton>(GetDlgCtrlID(button));
      if (IsWindowEnabled(button) && painter.ButtonOpacity(id) > 0.) {
        SetCapture(button);
        InvalidateRect(button, nullptr, FALSE);
      }
      return 0;
    }
    case WM_CANCELMODE:
      if (GetCapture() == button) ReleaseCapture();
      break;
    case WM_CAPTURECHANGED:
      InvalidateRect(button, nullptr, FALSE);
      return 0;
    case WM_LBUTTONUP:
      if (GetCapture() == button) {
        ReleaseCapture();
        POINT point{GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
        RECT rect{};
        GetClientRect(button, &rect);
        if (PtInRect(&rect, point)) {
          PostMessageW(GetParent(button), WM_COMMAND,
                       MAKEWPARAM(GetDlgCtrlID(button), BN_CLICKED),
                       reinterpret_cast<LPARAM>(button));
        }
      }
      return 0;
    case WM_NCDESTROY:
      KillTimer(button, kGlyph);
      RemoveWindowSubclass(button, ButtonProc, 1);
      break;
  }
  return DefSubclassProc(button, message, wparam, lparam);
}

RECT WorkArea(HMONITOR monitor) {
  MONITORINFO info{};
  info.cbSize = sizeof(info);
  if (!GetMonitorInfoW(monitor, &info)) {
    SystemParametersInfoW(SPI_GETWORKAREA, 0, &info.rcWork, 0);
  }
  return info.rcWork;
}

LONG Limit(LONG value, LONG low, LONG high) {
  return std::clamp(value, low, std::max(low, high));
}
}  // namespace

Overlay::Overlay(Action action) : action_(std::move(action)) {}

Overlay::~Overlay() {
  accessibility_.Clear(window_);
  if (window_) DestroyWindow(window_);
  UnregisterClassW(kPillClass, GetModuleHandleW(nullptr));
}

bool Overlay::Available() {
  if (window_) return true;
  if (!painter_.Available() || painter_.style.empty()) return false;
  WNDCLASSW type{};
  type.lpfnWndProc = Procedure;
  type.hInstance = GetModuleHandleW(nullptr);
  type.hCursor = LoadCursorW(nullptr, IDC_SIZEALL);
  type.lpszClassName = kPillClass;
  if (!RegisterClassW(&type) && GetLastError() != ERROR_CLASS_ALREADY_EXISTS)
    return false;
  const auto title = Wide(Text(painter_.style, "title"));
  window_ =
      CreateWindowExW(WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW | WS_EX_TOPMOST |
                          WS_EX_LAYERED,
                      kPillClass, title.c_str(), WS_POPUP | WS_CLIPCHILDREN, 0,
                      0, 1, 1, nullptr, nullptr, type.hInstance, this);
  if (!window_) return false;
  if (!SetLayeredWindowAttributes(window_, 0, 0, LWA_ALPHA)) {
    DestroyWindow(window_);
    window_ = nullptr;
    return false;
  }
  CreateButtons();
  return true;
}

void Overlay::CreateButtons() {
  for (auto id :
       {PillButton::kDiscard, PillButton::kPause, PillButton::kMain}) {
    HWND button = CreateWindowExW(
        WS_EX_NOACTIVATE, L"BUTTON", nullptr, WS_CHILD | BS_OWNERDRAW, 0, 0, 1,
        1, window_, reinterpret_cast<HMENU>(static_cast<INT_PTR>(id)),
        GetModuleHandleW(nullptr), nullptr);
    if (button)
      SetWindowSubclass(button, ButtonProc, 1,
                        reinterpret_cast<DWORD_PTR>(&painter_));
  }
}

void Overlay::Configure(const Map& values) {
  if (Text(values, "position") != Text(painter_.style, "position"))
    offset_ = {};
  painter_.style = values;
  painter_.reduced = Flag(values, "reducedMotion");
  painter_.text_scale =
      std::clamp(Read<double>(Field(values, "scale"), 1.), 1., 2.);
  painter_.line_width = static_cast<float>(
      std::clamp(Read<double>(Field(values, "lineWidth"), 1.), .5, 2.));
  if (!window_) return;
  SetWindowTextW(window_, Wide(Text(values, "title")).c_str());
  if (visibility_.Moving() && painter_.reduced) Transition(showing_);
  if (showing_) {
    const auto now = GetTickCount64() / 1000.;
    if (painter_.reduced) {
      for (auto& hover : painter_.hover) hover.Set(hover.Target(), now, true);
    }
    painter_.controls.Set(!painter_.frame.processing, now, painter_.reduced);
    painter_.playback.Set(painter_.frame.paused, now, painter_.reduced);
    painter_.PreparePreview(painter_.preview.Expanded(), now, painter_.reduced);
    Layout(false);
  }
  Animate();
}

bool Overlay::Present(const Map& values) {
  if (!Flag(values, "visible")) {
    if (!showing_) return true;
    if (dragging_) ReleaseCapture();
    // Keep the last frame intact until the pill has closed.
    Transition(false);
    Animate();
    return true;
  }
  if (!Available()) return false;
  auto& frame = painter_.frame;
  const bool active = Flag(values, "active");
  const bool align = !showing_ || (!frame.active && active);
  const auto now = GetTickCount64() / 1000.;
  const auto status = Wide(Text(values, "status"));
  ReadPreview(values, align, now, status);
  const bool instant = !showing_ || painter_.reduced;
  painter_.controls.Set(!frame.processing, now, instant);
  painter_.playback.Set(frame.paused, now, instant || !active || frame.processing);
  const bool keep = active && !align && painter_.preview.Expanded();
  painter_.PreparePreview(!frame.preview.empty() || keep, now, instant);
  Layout(align);
  if (!showing_) Transition(true);
  Describe(status);
  Animate();
  return true;
}

void Overlay::Transition(bool visible) {
  showing_ = visible;
  const bool compact = !painter_.preview.Expanded() && !painter_.frame.waiting;
  visibility_.Set(visible, GetTickCount64() / 1000., painter_.reduced, compact);
  ApplyVisibility();
  if (visible) ShowWindow(window_, SW_SHOWNOACTIVATE);
}

void Overlay::ApplyVisibility() {
  painter_.reveal = visibility_.Frame();
  const auto alpha = static_cast<BYTE>(std::lround(painter_.reveal.opacity * 255));
  SetLayeredWindowAttributes(window_, 0, alpha, LWA_ALPHA);
  if (!showing_ && !visibility_.Moving()) {
    accessibility_.Clear(window_);
    ShowWindow(window_, SW_HIDE);
    painter_.frame = {};
    painter_.preview = {};
    painter_.motion.Reset();
    painter_.hover = {};
  } else {
    ClipSurface();
    RedrawWindow(window_, nullptr, nullptr, RDW_INVALIDATE | RDW_ALLCHILDREN);
  }
}

void Overlay::Animate() {
  const auto& frame = painter_.frame;
  const bool animate = visibility_.Moving() ||
      (showing_ && !painter_.reduced &&
       (frame.processing || (frame.pause && !frame.paused) ||
        painter_.motion.Moving() || painter_.preview.Moving() ||
        painter_.controls.Moving() || painter_.playback.Moving()));
  if (animate == ticking_) return;
  if (animate) {
    ticking_ = SetTimer(window_, kMotion, 16, nullptr) != 0;
    if (!ticking_ && visibility_.Moving()) {
      visibility_.Set(showing_, GetTickCount64() / 1000., true, false);
      ApplyVisibility();
    }
  } else {
    KillTimer(window_, kMotion);
    ticking_ = false;
  }
}

void Overlay::Reset() {
  offset_ = {};
  if (showing_) Layout(true);
}

void Overlay::Follow(HMONITOR monitor) {
  if (field_monitor_ == monitor) return;
  field_monitor_ = monitor;
  if (monitor && showing_ && !dragging_ && monitor != monitor_) Layout(true);
}

POINT Overlay::Origin(const RECT& area, SIZE extent) const {
  const auto preset = Text(painter_.style, "position");
  const LONG margin = painter_.Pixels(30);
  LONG x = (area.left + area.right - extent.cx) / 2;
  if (preset == "topLeft" || preset == "bottomLeft") x = area.left + margin;
  if (preset == "topRight" || preset == "bottomRight")
    x = area.right - extent.cx - margin;
  const LONG y = preset.rfind("top", 0) == 0 ? area.top + margin
                                            : area.bottom - extent.cy - margin;
  return {x, y};
}

void Overlay::Layout(bool align) {
  if (align) {
    monitor_ = field_monitor_ ? field_monitor_
                              : MonitorFromWindow(GetForegroundWindow(),
                                                  MONITOR_DEFAULTTOPRIMARY);
  }
  const auto area = WorkArea(monitor_);
  const auto dpi = GetDpiForWindow(window_);
  painter_.scale = std::max(1., dpi / 96.);
  auto& frame = painter_.frame;
  const bool label = frame.active || !frame.preview.empty();
  frame.width = label ? painter_.preview.SurfaceWidth() : 214;
  frame.height = pill_layout::kBar + painter_.preview.Height();
  const auto width = painter_.Pixels(frame.width);
  // Reserve all five rows once. Animate the clipping region inside the
  // window so the desktop never has to reposition it for a text revision.
  frame.reserved = pill_layout::kBar + painter_.preview.Maximum();
  const auto height = painter_.Pixels(frame.reserved);
  const auto origin = Origin(area, {width, height});
  const auto x = origin.x + offset_.x;
  const auto y = origin.y + offset_.y;
  pixels_ = {width, height};
  SetWindowPos(window_, HWND_TOPMOST, Limit(x, area.left, area.right - width),
               Limit(y, area.top, area.bottom - height), width, height,
               SWP_NOACTIVATE | SWP_NOOWNERZORDER);
  ClipSurface();
  UpdateButton(PillButton::kDiscard,
               frame.active || frame.waiting || frame.dismissible, 0,
               frame.dismissible ? "dismiss" : frame.waiting ? "discardText" : "discard");
  UpdateButton(PillButton::kPause, frame.active && painter_.controls.Amount() > 0,
               pill_layout::PauseLeft(frame.width),
               frame.paused ? "resume" : "pause");
  UpdateButton(PillButton::kMain, true, pill_layout::MainLeft(frame.width),
               frame.waiting ? "insert" : (frame.active ? "stop" : "start"));
  InvalidateRect(window_, nullptr, FALSE);
}

// Window placement and accessible button rectangles stay put. Restrict
// both drawing and input to the rounded surface inside the reserved window.
void Overlay::ClipSurface() {
  const auto& frame = painter_.frame;
  const auto x = painter_.Pixels(painter_.reveal.InsetX(frame.width));
  const auto y = painter_.Pixels(painter_.reveal.InsetY(pill_layout::kBar));
  const auto top = pixels_.cy - painter_.Pixels(frame.height);
  const RECT bounds{x, top + y, pixels_.cx - x, pixels_.cy - y};
  if (EqualRect(&bounds, &clip_)) return;
  const auto diameter = painter_.Pixels(pill_layout::kBar) - 2 * y;
  auto region = CreateRoundRectRgn(bounds.left, bounds.top, bounds.right + 1,
                                   bounds.bottom + 1, diameter, diameter);
  if (!region) return;
  if (SetWindowRgn(window_, region, FALSE))
    clip_ = bounds;
  else
    DeleteObject(region);
}

void Overlay::UpdateButton(PillButton button, bool visible, int left,
                           const char* text) {
  HWND child = GetDlgItem(window_, static_cast<int>(button));
  if (!visible) {
    ShowWindow(child, SW_HIDE);
    return;
  }
  const auto size = painter_.Pixels(pill_layout::kTarget);
  SetWindowTextW(child, Wide(Text(painter_.style, text)).c_str());
  EnableWindow(child, (button != PillButton::kMain || !painter_.frame.pending) &&
                          (button != PillButton::kPause || painter_.frame.pause));
  const int x = button == PillButton::kMain ? pixels_.cx - size : painter_.Pixels(left);
  SetWindowPos(child, nullptr, x,
               pixels_.cy - size, size, size,
               SWP_NOZORDER | SWP_NOACTIVATE | SWP_SHOWWINDOW);
  InvalidateRect(child, nullptr, FALSE);
}

void Overlay::Move(LPARAM point) {
  POINT cursor{GET_X_LPARAM(point), GET_Y_LPARAM(point)};
  ClientToScreen(window_, &cursor);
  monitor_ = MonitorFromPoint(cursor, MONITOR_DEFAULTTONEAREST);
  const auto area = WorkArea(monitor_);
  const auto x = Limit(cursor.x - drag_.x, area.left, area.right - pixels_.cx);
  const auto y = Limit(cursor.y - drag_.y, area.top, area.bottom - pixels_.cy);
  const auto origin = Origin(area, pixels_);
  offset_ = {x - origin.x, y - origin.y};
  SetWindowPos(window_, HWND_TOPMOST, x, y, 0, 0, SWP_NOSIZE | SWP_NOACTIVATE);
}

void Overlay::Invoke(PillButton id) {
  switch (id) {
    case PillButton::kDiscard:
      action_(painter_.frame.dismissible ? "dismiss" : "cancel");
      break;
    case PillButton::kPause:
      action_("pause");
      break;
    case PillButton::kMain:
      action_("click");
      break;
  }
}

void Overlay::Tick() {
  if (showing_ && (painter_.controls.Moving() || painter_.playback.Moving())) {
    const auto now = GetTickCount64() / 1000.;
    painter_.controls.Step(now);
    painter_.playback.Step(now);
    const auto& frame = painter_.frame;
    UpdateButton(PillButton::kPause,
                 frame.active && painter_.controls.Amount() > 0,
                 pill_layout::PauseLeft(frame.width), frame.paused ? "resume" : "pause");
  }
  if (showing_ && painter_.preview.Moving()) {
    painter_.preview.Step(GetTickCount64() / 1000.);
    if (painter_.frame.height != pill_layout::kBar + painter_.preview.Height())
      Layout(false);
    Animate();
  }
  if (visibility_.Moving()) {
    visibility_.Step(GetTickCount64() / 1000.);
    ApplyVisibility();
    Animate();
  } else if (showing_) {
    InvalidateRect(window_, nullptr, FALSE);
  }
}

void Overlay::Drag(UINT message, LPARAM lparam) {
  switch (message) {
    case WM_LBUTTONDOWN:
      if (!showing_) return;
      drag_ = {GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
      // Disabled buttons can route their press to the parent while inserting.
      if (ChildWindowFromPointEx(window_, drag_, CWP_SKIPINVISIBLE) != window_)
        return;
      dragging_ = true;
      SetCapture(window_);
      return;
    case WM_MOUSEMOVE:
      if (dragging_) Move(lparam);
      return;
    case WM_LBUTTONUP:
      if (dragging_) {
        Move(lparam);
        ReleaseCapture();
      }
      dragging_ = false;
      return;
    case WM_CAPTURECHANGED:
      dragging_ = false;
      return;
  }
}

LRESULT Overlay::Handle(UINT message, WPARAM wparam, LPARAM lparam) {
  switch (message) {
    case WM_TIMER:
      if (wparam != kMotion || !ticking_) return 0;
      Tick();
      return 0;
    case WM_LBUTTONDOWN:
    case WM_MOUSEMOVE:
    case WM_LBUTTONUP:
    case WM_CAPTURECHANGED:
      Drag(message, lparam);
      return 0;
    case WM_DISPLAYCHANGE:
      field_monitor_ = nullptr;
      [[fallthrough]];
    case WM_DPICHANGED:
      if (showing_) PostMessageW(window_, WM_APP + 16, 0, 0);
      return 0;
    case WM_APP + 16:
      if (showing_) Layout(!dragging_);
      return 0;
    case WM_CLOSE:
      action_(painter_.frame.dismissible ? "dismiss" :
              painter_.frame.active || painter_.frame.waiting ? "cancel" : "show");
      return 0;
  }
  return HandleControl(message, wparam, lparam);
}

LRESULT Overlay::HandleControl(UINT message, WPARAM wparam, LPARAM lparam) {
  switch (message) {
    case WM_MOUSEACTIVATE:
      return MA_NOACTIVATE;
    case WM_PAINT:
      painter_.Background(window_);
      Animate();
      return 0;
    case WM_ERASEBKGND:
      return 1;
    case WM_DRAWITEM:
      if (lparam) painter_.Button(*reinterpret_cast<DRAWITEMSTRUCT*>(lparam));
      return TRUE;
    case WM_COMMAND:
      if (showing_ && HIWORD(wparam) == BN_CLICKED && lparam)
        Invoke(static_cast<PillButton>(LOWORD(wparam)));
      return 0;
  }
  return DefWindowProcW(window_, message, wparam, lparam);
}

LRESULT CALLBACK Overlay::Procedure(HWND window, UINT message, WPARAM wparam,
                                    LPARAM lparam) {
  auto* self =
      reinterpret_cast<Overlay*>(GetWindowLongPtrW(window, GWLP_USERDATA));
  if (message == WM_NCCREATE) {
    self = static_cast<Overlay*>(
        reinterpret_cast<CREATESTRUCTW*>(lparam)->lpCreateParams);
    self->window_ = window;
    SetWindowLongPtrW(window, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(self));
  }
  if (!self) return DefWindowProcW(window, message, wparam, lparam);
  return self->Handle(message, wparam, lparam);
}
