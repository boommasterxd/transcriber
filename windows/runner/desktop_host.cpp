#include "desktop_host.h"

#include <flutter/standard_method_codec.h>

#include <cstdlib>
#include <utility>

#include "clipboard.h"
#include "instance.h"
#include "shell_preferences.h"

DesktopHost::DesktopHost(HWND window, flutter::BinaryMessenger* messenger,
                         std::vector<std::string> files)
    : window_(window),
      files_(std::move(files)),
      channel_(messenger, "app/desktop",
               &flutter::StandardMethodCodec::GetInstance()),
      editor_(window,
              [this](const std::string& method, const std::string& id) {
                if (method == "release") {
                  Event(method, Value(std::atoi(id.c_str())));
                } else {
                  Event(method, Value(id));
                }
              },
              [this](HMONITOR monitor) { overlay_.Follow(monitor); }),
      overlay_([this](const std::string& action) { Activate(action); }),
      share_(window),
      keys_(window, [this](const std::string& action, int millis) {
        if (!capture_.Captures(action, GetForegroundWindow() == window_))
          return Activate(action, millis);
        if (action != "release") Event("capturedShortcut", Value(action));
      }),
      tray_(window) {
  if (files_.size() == 1 && files_.front() == "--autostart") {
    files_.clear();
    login_launch_ = true;
  }
  channel_.SetMethodCallHandler(
      [this](const auto& call, auto result) { Call(call, std::move(result)); });
}

DesktopHost::~DesktopHost() {
  if (keeping_screen_on_) SetThreadExecutionState(ES_CONTINUOUS);
  ready_ = false;
  RemovePropW(window_, L"Transcriber.Ready");
  channel_.SetMethodCallHandler(nullptr);
}

void DesktopHost::Restore() {
  login_launch_ = false;
  ShowWindow(window_, IsIconic(window_) ? SW_RESTORE : SW_SHOW);
  SetForegroundWindow(window_);
}

void DesktopHost::Open(const std::string& path) {
  Restore();
  if (path.empty()) return;
  if (ready_)
    Event("openAudio", Value(path));
  else if (files_.size() < 8)
    files_.push_back(path);
}

void DesktopHost::Event(const std::string& method, Value value) {
  if (ready_)
    channel_.InvokeMethod(method, std::make_unique<Value>(std::move(value)));
}

void DesktopHost::DictationShortcut(const std::string& action) {
  if (!quitting_ && (dictating_ || (waiting_ && action == "shortcutDiscard")))
    Event(action);
}

void DesktopHost::Activate(const std::string& action, int elapsed) {
  if (!ready_ || quitting_) return;
  if (action == "shortcutPause" || action == "shortcutDiscard")
    return DictationShortcut(action);
  if (action == "click" &&
      !pill_click_.Accept(!dictating_ && !waiting_,
                          std::chrono::milliseconds(GetDoubleClickTime()))) return;
  if (action == "press" || action == "click") {
    if (dictating_) return Event("finish");
    if (waiting_) return Event("insert");
    if (!overlay_.Available()) return Event("overlayUnavailable");
    if (GetForegroundWindow() == window_) return Event(action, Value(std::string("app")));
    editor_.Press(action, clipboard_);
  } else if (action == "show") {
    if (GetForegroundWindow() == window_) return Event(action, Value(std::string("app")));
    editor_.TogglePill();
  } else if (action == "release") {
    editor_.Release(elapsed);
  } else {
    Event(action);
  }
}

std::optional<LRESULT> DesktopHost::Message(UINT message, WPARAM wparam,
                                            LPARAM lparam) {
  if (message == WM_COPYDATA) {
    std::string path;
    if (!Instance::Receive(wparam, lparam, &path)) return FALSE;
    Open(path);
    return TRUE;
  }
  if (message == WM_CLOSE && ready_ && !quitting_) {
    if (background_) {
      ShowWindow(window_, recording_ || !tray_.Available() ? SW_MINIMIZE
                                                           : SW_HIDE);
    } else {
      Event("requestQuit");
    }
    return 0;
  }
  const auto action = tray_.Message(message, wparam, lparam);
  if (action != TrayIcon::Action::kIgnore) {
    if (action == TrayIcon::Action::kOpen) Restore();
    if (action == TrayIcon::Action::kQuit) Event("requestQuit");
    return 0;
  }
  if (keys_.Message(message, wparam) || editor_.Message(message, wparam) ||
      share_.Message(message, wparam))
    return 0;
  return std::nullopt;
}

void DesktopHost::Ready(Result& result) {
  ready_ = true;
  // Only an initialized Dart isolate can accept an audio handoff. A window
  // alone can also mean the user is looking at the bootstrap failure screen.
  SetPropW(window_, L"Transcriber.Ready", window_);
  flutter::EncodableList files;
  for (const auto& file : files_) {
    if (files.size() >= 8) break;
    files.emplace_back(file);
  }
  files_.clear();
  result.Success(Value(std::move(files)));
}

void DesktopHost::Edit(const std::string& method, const Value* input,
                       std::shared_ptr<Result> result) {
  if (method == "validate") {
    if (Read<std::string>(input) == "app")
      return result->Success(Value(GetForegroundWindow() == window_));
    return editor_.Validate(Read<std::string>(input), [result](bool ok) {
      result->Success(Value(ok));
    });
  }
  if (method == "prepare") {
    const auto original = Read<std::string>(input);
    if (!(original.empty() ? waiting_ : dictating_))
      return result->Success(Value(std::string()));
    if (GetForegroundWindow() == window_) return result->Success(Value(std::string("app")));
    const bool native_origin = original != "app" && original != "unbound";
    return editor_.Prepare(native_origin ? original : "", [result](const std::string& id) {
      result->Success(Value(id));
    });
  }
  const auto* commit = input ? std::get_if<Map>(input) : nullptr;
  if (!commit) return result->Error("invalid");
  editor_.Commit(Text(*commit, "id"), Wide(Text(*commit, "text")),
                 clipboard_ && Flag(*commit, "clipboard"),
                 [result](InsertResult done) {
                   result->Success(Value(std::string(InsertName(done))));
                 });
}

void DesktopHost::Configure(const Map& args) {
  background_ = !quitting_ && Flag(args, "background");
  clipboard_ = Flag(args, "clipboard");
  recording_ = Flag(args, "recording");
  automatic_ = Flag(args, "automatic");
  editor_.Observe(automatic_, visible_);
  tray_.Configure(background_ || login_launch_, Wide(Text(args, "open")), Wide(Text(args, "quit")));
  overlay_.Configure(args);
}

void DesktopHost::Bind(const Map& args, Result& result) {
  if (!keys_.Bind({Text(args, "dictate"), Text(args, "show"),
                   Text(args, "pause"), Text(args, "discard")})) {
    return result.Error("shortcut");
  }
  result.Success(Value(Map{}));
}

void DesktopHost::Quit(Result& result) {
  if (!quitting_ && !PostMessageW(window_, WM_CLOSE, 0, 0)) {
    return result.Error("quit");
  }
  quitting_ = true;
  result.Success();
}

void DesktopHost::LaunchAction(const std::string& method, const Value* input,
                               Result& result) {
  if (method == "autostart") {
    const auto state = LoginStart(input ? std::get_if<bool>(input) : nullptr);
    if (state.empty()) return result.Error("autostart");
    return result.Success(Value(state));
  }
  if (method == "installUpdate") {
    if (!LaunchInstaller(window_, Wide(Read<std::string>(input))))
      return result.Error("install");
  } else {
    const auto icon = AccentIcon(Read<std::string>(input));
    tray_.Accent(icon);
    UpdateStartIcon(icon);
  }
  result.Success();
}

void DesktopHost::Present(const Map& args) {
  visible_ = Flag(args, "visible");
  dictating_ = Flag(args, "active");
  waiting_ = Flag(args, "waiting");
  editor_.Observe(automatic_, visible_);
  if (!overlay_.Present(args)) Event("overlayUnavailable");
}

void DesktopHost::Call(const flutter::MethodCall<Value>& call,
                       std::unique_ptr<Result> result) {
  const auto& method = call.method_name();
  const auto* input = call.arguments();
  const auto* args = input ? std::get_if<Map>(input) : nullptr;
  if (method == "autostart" || method == "installUpdate" ||
      method == "launcherAccent")
    return LaunchAction(method, input, *result);
  if (method == "ready") return Ready(*result);
  if (method == "quit") return Quit(*result);
  if (method == "validate" || method == "prepare" || method == "commit")
    return Edit(method, input, std::move(result));
  if (method == "bind" && args) return Bind(*args, *result);
  CallWindow(method, input, args, *result);
}

void DesktopHost::CallWindow(const std::string& method, const Value* input,
                             const Map* args, Result& result) {
  if (method == "configure" && args) {
    Configure(*args);
  } else if (method == "present" && args) {
    Present(*args);
  } else if (method == "keepScreenOn" && args) {
    // Both transitions run on the platform thread, even with the window hidden.
    keeping_screen_on_ = Flag(*args, "enabled");
    const EXECUTION_STATE required = ES_DISPLAY_REQUIRED | ES_SYSTEM_REQUIRED;
    SetThreadExecutionState(ES_CONTINUOUS | (keeping_screen_on_ ? required : 0));
  } else if (method == "captureShortcuts") {
    capture_.SetEditing(Read<bool>(input));
  } else if (method == "shareText" && args) {
    const bool shown =
        share_.Show(Wide(Text(*args, "text")), Wide(Text(*args, "title")));
    return result.Success(Value(shown));
  } else if (method == "copyText") {
    if (!CopyText(window_, Wide(Read<std::string>(input))))
      return result.Error("copy");
  } else if (method == "end") {
    editor_.End(Read<std::string>(input));
  } else if (method == "resetPill") {
    overlay_.Reset();
  } else if (method == "presentMain") {
    Restore();
  } else {
    return result.NotImplemented();
  }
  result.Success();
}
