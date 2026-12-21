#include "flutter_window.h"

#include <optional>
#include <utility>

#include "desktop_host.h"
#include "flutter/generated_plugin_registrant.h"
#include "window_frame.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project,
                             std::vector<std::string> files)
    : project_(project), files_(std::move(files)) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  auto create = [&] {
    return std::make_unique<flutter::FlutterViewController>(
        frame.right - frame.left, frame.bottom - frame.top, project_);
  };
  auto controller = create();
  // Remote desktops and VMs may have no usable Direct3D surface. The default
  // renderer cannot fall back to software when that happens.
  if (!controller->view()) {
    controller.reset();
    project_.set_impeller_switch(flutter::ImpellerSwitch::Disabled);
    controller = create();
  }
  if (!controller->engine() || !controller->view()) return false;
  flutter_controller_ = std::move(controller);
  RegisterPlugins(flutter_controller_->engine());
  // Setup has window controls, but no tray, audio handoff or dictation host.
  if (project_.dart_entrypoint() != "installerMain") {
    desktop_ = std::make_unique<DesktopHost>(
        GetHandle(), flutter_controller_->engine()->messenger(),
        std::move(files_));
  }
  HWND view = flutter_controller_->view()->GetNativeWindow();
  SetChildContent(view);
  frame_ = std::make_unique<WindowFrame>(
      GetHandle(), view, flutter_controller_->engine()->messenger());

  flutter_controller_->engine()->SetNextFrameCallback([this]() {
    if (!desktop_ || !desktop_->LoginLaunch()) Show();
    else if (!GetPropW(GetHandle(), L"Transcriber.Ready"))
      ShowWindow(GetHandle(), SW_SHOWMINNOACTIVE);
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  frame_.reset();
  desktop_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (frame_) {
    auto handled = frame_->Message(message, wparam, lparam);
    if (handled) return *handled;
  }
  if (desktop_) {
    auto handled = desktop_->Message(message, wparam, lparam);
    if (handled) return *handled;
  }
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      if (flutter_controller_)
        flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
