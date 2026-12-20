#include <windows.h>

#include <array>
#include <cstdio>
#include <cwchar>
#include <optional>
#include <stdexcept>
#include <string>

#include "editor.h"

namespace {
constexpr wchar_t kWindowClass[] = L"Transcriber.EditorTest";
constexpr UINT kFocus = WM_APP + 1;
constexpr UINT kVerify = WM_APP + 2;
enum Field { kPlain = 1, kPassword, kReadOnly, kOther };
Editor* editor = nullptr;

void Require(bool condition, const char* message) {
  if (!condition) throw std::runtime_error(message);
}

bool TextIs(HWND field, const wchar_t* expected) {
  wchar_t text[32] = {};
  GetWindowTextW(field, text, 32);
  return std::wcscmp(text, expected) == 0;
}

bool VerifyFields(HWND window, bool inserted, bool selected) {
  const HWND plain = GetDlgItem(window, kPlain);
  DWORD start = 0;
  DWORD end = 0;
  SendMessageW(plain, EM_GETSEL, reinterpret_cast<WPARAM>(&start),
               reinterpret_cast<LPARAM>(&end));
  return TextIs(plain, inserted ? L"abXcd" : L"abcd") &&
         TextIs(GetDlgItem(window, kPassword), L"password") &&
         TextIs(GetDlgItem(window, kReadOnly), L"locked") &&
         TextIs(GetDlgItem(window, kOther), L"second") &&
         (!selected || (start == 1 && end == 3));
}

LRESULT CALLBACK WindowProc(HWND window, UINT message, WPARAM wparam,
                            LPARAM lparam) {
  if (editor && editor->Message(message, wparam)) return 0;
  switch (message) {
    case kFocus: {
      SetForegroundWindow(window);
      const HWND field = GetDlgItem(window, static_cast<int>(wparam));
      SetFocus(field);
      SendMessageW(field, EM_SETSEL, lparam ? 1 : 2, lparam ? 3 : 2);
      return GetForegroundWindow() == window && GetFocus() == field;
    }
    case kVerify:
      return VerifyFields(window, wparam != 0, lparam != 0);
    case WM_TIMER:
      DestroyWindow(window);
      return 0;
    case WM_DESTROY:
      PostQuitMessage(0);
      return 0;
    default:
      return DefWindowProcW(window, message, wparam, lparam);
  }
}

HWND CreateTestWindow() {
  WNDCLASSW type{};
  type.lpfnWndProc = WindowProc;
  type.hInstance = GetModuleHandleW(nullptr);
  type.hbrBackground =
      reinterpret_cast<HBRUSH>(static_cast<INT_PTR>(COLOR_WINDOW + 1));
  type.lpszClassName = kWindowClass;
  Require(RegisterClassW(&type) != 0, "Could not register test window.");
  HWND window = CreateWindowExW(0, kWindowClass, L"Transcriber editor fixture",
                                WS_OVERLAPPEDWINDOW, 80, 80, 320, 220, nullptr,
                                nullptr, type.hInstance, nullptr);
  Require(window != nullptr, "Could not create test window.");
  return window;
}

int RunFixture(HWND window) {
  struct Control {
    Field id;
    const wchar_t* text;
    DWORD style;
  };
  constexpr std::array<Control, 4> controls{{
      {kPlain, L"abcd", 0},
      {kPassword, L"password", ES_PASSWORD},
      {kReadOnly, L"locked", ES_READONLY},
      {kOther, L"second", 0},
  }};
  for (const auto& field : controls) {
    const auto id = reinterpret_cast<HMENU>(static_cast<INT_PTR>(field.id));
    Require(CreateWindowExW(0, L"EDIT", field.text,
                            WS_CHILD | WS_VISIBLE | WS_BORDER | field.style,
                            12, 32 * field.id - 20, 240, 26, window, id,
                            GetModuleHandleW(nullptr), nullptr) != nullptr,
            "Could not create a native edit control.");
  }
  ShowWindow(window, SW_SHOWNORMAL);
  Require(SetTimer(window, 1, 20000, nullptr) != 0,
          "Could not start fixture watchdog.");
  MSG message{};
  BOOL status;
  while ((status = GetMessageW(&message, nullptr, 0, 0)) > 0) {
    TranslateMessage(&message);
    DispatchMessageW(&message);
  }
  return status < 0 ? 1 : 0;
}

struct FixtureProcess {
  DWORD pid = 0;
  HANDLE process = nullptr;
  HWND window = nullptr;

  FixtureProcess() {
    std::wstring path(32768, L'\0');
    const DWORD length = GetModuleFileNameW(nullptr, path.data(),
                                            static_cast<DWORD>(path.size()));
    Require(length && length < path.size(), "Could not locate fixture bundle.");
    path.resize(length);
    std::wstring command = L"\"" + path + L"\" --fixture";
    STARTUPINFOW startup{};
    startup.cb = sizeof(startup);
    PROCESS_INFORMATION information{};
    Require(CreateProcessW(path.c_str(), command.data(), nullptr, nullptr, FALSE,
                           0, nullptr, nullptr, &startup, &information) != FALSE,
            "Could not launch the separate editor fixture.");
    CloseHandle(information.hThread);
    pid = information.dwProcessId;
    process = information.hProcess;
  }

  ~FixtureProcess() {
    if (window) PostMessageW(window, WM_CLOSE, 0, 0);
    if (WaitForSingleObject(process, 1200) == WAIT_TIMEOUT) {
      TerminateProcess(process, 1);
      WaitForSingleObject(process, 1200);
    }
    CloseHandle(process);
  }

  FixtureProcess(const FixtureProcess&) = delete;
  FixtureProcess& operator=(const FixtureProcess&) = delete;

  static BOOL CALLBACK Find(HWND candidate, LPARAM data) {
    auto& fixture = *reinterpret_cast<FixtureProcess*>(data);
    DWORD owner = 0;
    GetWindowThreadProcessId(candidate, &owner);
    if (owner != fixture.pid || !IsWindowVisible(candidate) ||
        !GetDlgItem(candidate, kOther)) {
      return TRUE;
    }
    fixture.window = candidate;
    return FALSE;
  }

  void Send(UINT message, WPARAM field, LPARAM mode, const char* error) const {
    DWORD_PTR accepted = 0;
    Require(SendMessageTimeoutW(window, message, field, mode,
                               SMTO_ERRORONEXIT | SMTO_ABORTIFHUNG, 1000,
                               &accepted) && accepted == TRUE,
            error);
  }

  void Focus(Field field, bool select = false) const {
    Send(kFocus, field, select, "Could not focus the fixture's native control.");
  }

  void Verify(bool inserted, bool selected = false) const {
    Send(kVerify, inserted, selected, "The fixture text or selection changed.");
  }
};

template <typename Condition>
void Await(Condition done, const char* error) {
  const ULONGLONG start = GetTickCount64();
  while (!done()) {
    Require(GetTickCount64() - start < 2000, error);
    MsgWaitForMultipleObjectsEx(0, nullptr, 20, QS_ALLINPUT, MWMO_INPUTAVAILABLE);
    MSG message{};
    while (PeekMessageW(&message, nullptr, 0, 0, PM_REMOVE)) {
      TranslateMessage(&message);
      DispatchMessageW(&message);
    }
  }
}

class EditorSession {
 public:
  explicit EditorSession(HWND owner)
      : target_(owner, [this](const std::string& action, const std::string& id) {
          notification_ = action;
          capture_ = id;
        }, [](HMONITOR monitor) {
          if (monitor)
            Require(monitor == MonitorFromWindow(GetForegroundWindow(),
                                                  MONITOR_DEFAULTTONEAREST),
                    "The fixture field was located on the wrong screen.");
        }) {
    editor = &target_;
  }

  ~EditorSession() { editor = nullptr; }

  std::string Start(const char* expected = "start") {
    capture_.reset();
    target_.Press("start", false);
    Await([&] { return capture_.has_value(); }, "Editor capture did not reply.");
    Require(notification_ == expected, "Unexpected editor capture status.");
    Require(capture_->empty() == (notification_ != "start"),
            "Unexpected editor capture ID.");
    return *capture_;
  }

  std::string Prepare(const std::string& id) {
    std::optional<std::string> destination;
    target_.Prepare(id, [&](const std::string& result) { destination = result; });
    Await([&] { return destination.has_value(); }, "Target binding did not reply.");
    Require(!destination->empty(), "Could not bind dictation destination.");
    return *destination;
  }

  void Insert(const std::string& id, InsertResult expected) {
    std::optional<InsertResult> outcome;
    target_.Commit(id, L"X", false,
                   [&](InsertResult result) { outcome = result; });
    Await([&] { return outcome.has_value(); }, "Editor insertion did not reply.");
    Require(*outcome == expected, "Unexpected insertion result.");
  }

  void End(const std::string& id) { target_.End(id); }

 private:
  std::string notification_;
  std::optional<std::string> capture_;
  Editor target_;
};

void RunEditorTest(HWND owner) {
  FixtureProcess fixture;
  AllowSetForegroundWindow(fixture.pid);
  Await([&] {
    EnumWindows(FixtureProcess::Find, reinterpret_cast<LPARAM>(&fixture));
    return fixture.window != nullptr;
  }, "Native editor fixture did not open.");
  EditorSession session(owner);

  fixture.Focus(kPassword);
  session.Start("noField");
  fixture.Focus(kReadOnly);
  session.Start("noField");
  fixture.Focus(kPlain, true);
  session.Start("selectionActive");
  fixture.Verify(false, true);

  fixture.Focus(kPlain);
  const auto original = session.Start();
  const auto changed = session.Prepare(original);
  fixture.Focus(kOther);
  session.Insert(changed, InsertResult::kNotSent);
  fixture.Verify(false);
  session.End(changed);

  fixture.Focus(kPlain);
  const auto returning = session.Start();
  fixture.Focus(kOther);
  fixture.Focus(kPlain);
  const auto destination = session.Prepare(returning);
  session.Insert(destination, InsertResult::kInserted);
  session.Insert(destination, InsertResult::kUncertain);
  fixture.Verify(true);
  session.End(destination);
}
}  // namespace

int wmain(int argc, wchar_t** argv) {
  try {
    const HWND window = CreateTestWindow();
    if (argc == 2 && std::wcscmp(argv[1], L"--fixture") == 0) {
      return RunFixture(window);
    }
    RunEditorTest(window);
    DestroyWindow(window);
    std::puts("Windows UI Automation checked editor insertion and protections.");
    return 0;
  } catch (const std::exception& error) {
    std::fprintf(stderr, "%s\n", error.what());
    return 1;
  }
}
