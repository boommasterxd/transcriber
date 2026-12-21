#include <windows.h>

#include <commctrl.h>
#include <flutter/dart_project.h>
#include <roapi.h>

#include <algorithm>
#include <utility>

#include "flutter_window.h"
#include "instance.h"
#include "shell_preferences.h"
#include "utils.h"

namespace {
int Run(Instance& instance, std::vector<std::string> paths) {
  INITCOMMONCONTROLSEX controls{sizeof(INITCOMMONCONTROLSEX),
                                ICC_STANDARD_CLASSES};
  InitCommonControlsEx(&controls);
  flutter::DartProject project(L"data");
  const bool setup = paths.size() == 4 && paths.front() == "--install-wizard";
  if (setup) {
    paths.erase(paths.begin());
    project.set_dart_entrypoint("installerMain");
    project.set_dart_entrypoint_arguments(paths);
    paths.clear();
  }
  FlutterWindow window(project, std::move(paths));
  RECT work{};
  SystemParametersInfoW(SPI_GETWORKAREA, 0, &work, 0);
  const auto dpi = static_cast<int>(GetDpiForSystem());
  const int width = MulDiv(work.right - work.left, 96, dpi);
  const int height = MulDiv(work.bottom - work.top, 96, dpi);
  const auto w = std::clamp(width - 72, 480, setup ? 864 : 1180);
  const auto h = std::clamp(height - 72, 440, setup ? 572 : 800);
  Win32Window::Point origin(
      static_cast<unsigned>(std::max(0, (width - w) / 2)),
      static_cast<unsigned>(std::max(0, (height - h) / 2)));
  Win32Window::Size size(static_cast<unsigned>(w), static_cast<unsigned>(h));
  const auto title = setup ? L"Transcriber Setup" : L"Transcriber";
  if (!window.Create(title, origin, size)) return EXIT_FAILURE;
  window.SetQuitOnClose(true);
  instance.Ready();
  MSG msg{};
  while (GetMessageW(&msg, nullptr, 0, 0) > 0) {
    TranslateMessage(&msg);
    DispatchMessageW(&msg);
  }
  return EXIT_SUCCESS;
}
}  // namespace

int APIENTRY wWinMain(HINSTANCE, HINSTANCE, wchar_t*, int) {
  // Dart loads bundled code assets with LOAD_WITH_ALTERED_SEARCH_PATH.
  // Exclude the caller's working directory and resolve SQLite only from the
  // installed bundle before the first isolate starts.
  if (!SetDllDirectoryW(L"")) return EXIT_FAILURE;
  Instance instance;
  auto paths = GetCommandLineArguments();
  if (!instance.primary() && !paths.empty() && paths.front() == "--install-wizard")
    return EXIT_FAILURE;
  if (paths.size() == 1 && paths.front() == "--autostart" &&
      (!instance.primary() || LoginStart(nullptr) != "on"))
    return EXIT_SUCCESS;
  if (!instance.primary())
    return instance.Forward(paths) ? EXIT_SUCCESS : EXIT_FAILURE;
  HMODULE sqlite = LoadLibraryExW(L"sqlite3.dll", nullptr,
                                  LOAD_LIBRARY_SEARCH_APPLICATION_DIR);
  if (!sqlite) return EXIT_FAILURE;

  if (!AttachConsole(ATTACH_PARENT_PROCESS) && IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }
  if (FAILED(RoInitialize(RO_INIT_SINGLETHREADED))) return EXIT_FAILURE;
  const int result = Run(instance, std::move(paths));
  RoUninitialize();
  FreeLibrary(sqlite);
  return result;
}
