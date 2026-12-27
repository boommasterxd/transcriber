#include <windows.h>

#include <array>
#include <chrono>
#include <cstdio>
#include <cwchar>
#include <optional>
#include <stdexcept>
#include <string>

#include "browser_paste.h"
#include "clipboard_formats.h"
#include "editor.h"
#include "editor_control.h"
#include "scintilla_caret.h"

namespace {
constexpr wchar_t kWindowClass[] = L"Transcriber.EditorTest";
constexpr UINT kFocus = WM_APP + 1;
constexpr UINT kVerify = WM_APP + 2;
enum Field { kPlain = 1, kPassword, kReadOnly, kOther };
Editor* editor = nullptr;

void Require(bool condition, const char* message) {
  if (!condition) throw std::runtime_error(message);
}

void CheckClipboardFormats() {
  const auto& hints = paste::Privacy();
  const auto off = [](UINT format) {
    Require(format == paste::Privacy().history || format == paste::Privacy().cloud,
            "Requested data from a protected clipboard item.");
    return true;
  };
  paste::ClipboardFormats offer;
  Require(offer.Include(CF_UNICODETEXT) && offer.Include(CF_LOCALE) &&
              offer.Include(CF_TEXT) && offer.Include(CF_OEMTEXT),
          "Could not inspect standard text formats.");
  const auto ordinary = offer.Plan(off);
  Require(ordinary && ordinary->count(CF_UNICODETEXT), "Lost restorable text.");
  Require(offer.Include(hints.cloud) && offer.Include(hints.history),
          "Could not classify clipboard privacy flags.");
  Require(!offer.Plan([](UINT) { return false; }),
          "A history opt-in was mistaken for a private copy.");
  const auto password = offer.Plan(off);
  Require(password && password->empty(), "Requested protected text for restoration.");
  Require(offer.Include(RegisterClipboardFormatW(L"HTML Format")) &&
              !offer.Plan(off),
          "A history flag allowed formatted content to be discarded.");
  paste::ClipboardFormats marked;
  Require(marked.Include(hints.exclude) && !marked.Plan(off) &&
              marked.Include(CF_UNICODETEXT),
          "An exclusion marker alone was mistaken for text.");
  const auto excluded = marked.Plan(off);
  Require(excluded && excluded->empty(), "Tried to read an excluded copy.");
  Require(!marked.Include(CF_HDROP) && marked.Include(CF_BITMAP) &&
              !marked.Plan(off),
          "A protected preview allowed a file or image to be discarded.");
}

void CheckApplicationCopies() {
  const auto ordinary = [](UINT) { return false; };
  paste::ClipboardFormats ole;
  for (const auto* wrapper : {L"DataObject", L"Ole Private Data", L"System.String"}) {
    Require(ole.Include(RegisterClipboardFormatW(wrapper)),
            "An OLE text wrapper blocked a standard copy.");
  }
  Require(!ole.Plan(ordinary) && ole.Include(CF_UNICODETEXT),
          "Private OLE bookkeeping alone cannot restore a text copy.");
  const auto text = ole.Plan(ordinary);
  Require(text && text->size() == 1 && text->count(CF_UNICODETEXT),
          "Tried to read or republish a process-specific OLE object.");

  for (const auto* name : {L"Chromium internal source RFH token",
                           L"Chromium internal source URL", L"text/x-moz-url-priv"}) {
    const auto source = RegisterClipboardFormatW(name);
    paste::ClipboardFormats browser;
    Require(browser.Include(source) && !browser.Plan(ordinary) &&
                browser.Include(CF_UNICODETEXT),
            "Browser origin metadata was mistaken for a standalone copy.");
    const auto copy = browser.Plan(ordinary);
    Require(copy && copy->size() == 2 &&
                copy->at(CF_UNICODETEXT) == paste::Storage::kContent &&
                copy->at(source) == paste::Storage::kOrigin,
            "An ordinary browser copy lost its origin.");
    Require(browser.Include(paste::Privacy().exclude), "Missing exclusion flag.");
    const auto secret = browser.Plan(ordinary);
    Require(secret && secret->empty(), "Requested protected browser data.");
  }

  paste::ClipboardFormats rich;
  Require(rich.Include(CF_UNICODETEXT), "Missing plain text.");
  for (const auto* name : {L"text/x-moz-url-priv", L"HTML Format", L"text/html",
                           L"text/_moz_htmlcontext", L"text/_moz_htmlinfo"}) {
    Require(rich.Include(RegisterClipboardFormatW(name)),
            "A Firefox formatting or origin field blocked an ordinary copy.");
  }
  const auto formatted = rich.Plan(ordinary);
  Require(formatted && formatted->size() == 6, "Lost Firefox clipboard data.");
  Require(rich.Include(paste::Privacy().exclude) && !rich.Plan(ordinary),
          "A protected rich copy was mistaken for plain text.");
}

void CheckBrowserPrefetch() {
  using Clock = std::chrono::steady_clock;
  Microsoft::WRL::ComPtr<paste::BrowserEdit> change;
  change.Attach(new paste::BrowserEdit());
  change->HandleAutomationEvent(nullptr, UIA_Text_TextChangedEventId);
  change->Rendered();
  change->HandleAutomationEvent(nullptr, UIA_Text_TextSelectionChangedEventId);
  Require(!change->WaitUntil(Clock::now()),
          "A browser prefetch released the old copy before the paste.");
  change->HandleAutomationEvent(nullptr, UIA_Text_TextChangedEventId);
  Require(change->WaitUntil(Clock::now()),
          "The edit did not release the pending clipboard restoration.");
}

LRESULT CALLBACK ScintillaProc(HWND window, UINT message, WPARAM wparam,
                               LPARAM lparam) {
  // Change a single property without changing the focused window.
  const auto changed = GetWindowLongPtrW(window, GWLP_USERDATA);
  if (changed < 0) {
    if (message == scintilla::kLength) return 7;
    if (message == scintilla::kPosition) return 1;
    if (message == scintilla::kAnchor) return -changed;
    if (message == scintilla::kEmpty) return 0;
  }
  if (changed && changed == message) return 2;
  switch (message) {
    case scintilla::kDocument:
    case scintilla::kFocus:
    case scintilla::kLines:
    case scintilla::kSelections:
    case scintilla::kEmpty:
      return 1;
    case scintilla::kCodePage:
      return CP_UTF8;
    default:
      return DefWindowProcW(window, message, wparam, lparam);
  }
}

void CheckScintilla(HWND other) {
  WNDCLASSW type{};
  type.hInstance = GetModuleHandleW(nullptr);
  type.lpszClassName = L"Scintilla";
  type.lpfnWndProc = ScintillaProc;
  Require(RegisterClassW(&type) != 0, "Could not register Scintilla fixture.");
  HWND window = CreateWindowW(type.lpszClassName, L"", 0, 0, 0, 1, 1, nullptr,
                              nullptr, type.hInstance, nullptr);
  bool selected = false;
  scintilla::Caret caret;
  Require(window && !caret.Check(other, &selected) &&
              caret.Check(window, &selected) && !selected &&
              caret.Check(window, &selected),
          "Could not verify an empty Scintilla document.");
  for (const auto change : {scintilla::kDocument, scintilla::kReadOnly,
                            scintilla::kVirtualCaret, scintilla::kAutoComplete,
                            scintilla::kUndoPosition, scintilla::kCodePage}) {
    SetWindowLongPtrW(window, GWLP_USERDATA, change);
    Require(!caret.Check(window, &selected),
            "Accepted an unsafe or changed document on the same window.");
  }
  for (const auto change : {scintilla::kSelections, scintilla::kMode}) {
    SetWindowLongPtrW(window, GWLP_USERDATA, change);
    Require(!caret.Check(window, &selected) && selected,
            "Accepted multiple cursors or a rectangular selection.");
  }
  scintilla::Caret selection;
  SetWindowLongPtrW(window, GWLP_USERDATA, -4);
  Require(selection.Check(window, &selected) && !selected,
          "A single reversed stream selection must allow pasting.");
  SetWindowLongPtrW(window, GWLP_USERDATA, -5);
  Require(!selection.Check(window, &selected),
          "A different selection anchor must invalidate the target.");
  DestroyWindow(window);
}

bool TextIs(HWND field, const wchar_t* expected) {
  wchar_t text[32] = {};
  GetWindowTextW(field, text, 32);
  return std::wcscmp(text, expected) == 0;
}

bool VerifyFields(HWND window, WPARAM inserted, bool selected) {
  const HWND plain = GetDlgItem(window, kPlain);
  DWORD start = 0;
  DWORD end = 0;
  SendMessageW(plain, EM_GETSEL, reinterpret_cast<WPARAM>(&start),
               reinterpret_cast<LPARAM>(&end));
  return TextIs(plain, inserted ? L"abXcd" : L"abcd") &&
         TextIs(GetDlgItem(window, kPassword), L"password") &&
         TextIs(GetDlgItem(window, kReadOnly), L"locked") &&
         TextIs(GetDlgItem(window, kOther), inserted == 2 ? L"sXond" : L"second") &&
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
      SendMessageW(field, EM_SETSEL, lparam ? 1 : 2, lparam ? lparam + 2 : 2);
      return GetForegroundWindow() == window && GetFocus() == field;
    }
    case kVerify:
      return VerifyFields(window, wparam, lparam != 0);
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
  // WinForms subclasses EDIT and registers a generated window class name.
  constexpr auto forms = L"WindowsForms10.EDIT.app.0.fixture";
  WNDCLASSW edit{};
  Require(GetClassInfoW(nullptr, L"EDIT", &edit) != 0, "Missing EDIT class.");
  edit.lpszClassName = forms;
  edit.hInstance = GetModuleHandleW(nullptr);
  Require(RegisterClassW(&edit) != 0, "Could not register WinForms fixture.");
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
    const auto* type = field.id == kOther ? forms : L"EDIT";
    Require(CreateWindowExW(0, type, field.text,
                            WS_CHILD | WS_VISIBLE | WS_BORDER | field.style,
                            12, 32 * field.id - 20, 240, 26, window, id,
                            GetModuleHandleW(nullptr), nullptr) != nullptr,
            "Could not create a native edit control.");
  }
  SendMessageW(GetDlgItem(window, kOther), EM_SETLIMITTEXT, 6, 0);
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

  void Focus(Field field, int select = 0) const {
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
  Require(editor_control::NativeEdit(L"RichEditD2DPT") &&
              editor_control::NativeEdit(L"WindowsForms10.RICHEDIT50W.app.0.test") &&
              !editor_control::NativeEdit(L"EditPreview") &&
              !editor_control::NativeEdit(L"WindowsForms10.EDITABLE.app.0.test"),
          "Native edit classes must match the complete control name.");
  FixtureProcess fixture;
  AllowSetForegroundWindow(fixture.pid);
  Await([&] {
    EnumWindows(FixtureProcess::Find, reinterpret_cast<LPARAM>(&fixture));
    return fixture.window != nullptr;
  }, "Native editor fixture did not open.");
  EditorSession session(owner);

  fixture.Focus(kOther, 1);
  const auto range = session.Prepare(session.Start());
  fixture.Focus(kOther, 2);
  session.Insert(range, InsertResult::kNotSent);
  session.End(range);
  fixture.Verify(false);
  fixture.Focus(kOther);
  session.End(session.Start());
  fixture.Focus(kPassword);
  session.Start("noField");
  fixture.Focus(kReadOnly);
  session.Start("noField");
  fixture.Focus(kPlain, 1);
  session.End(session.Start());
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

  const auto beforeSwitch = session.Start();
  fixture.Focus(kOther, 1);
  const auto replacement = session.Prepare(beforeSwitch);
  session.Insert(replacement, InsertResult::kInserted);
  session.Insert(replacement, InsertResult::kUncertain);
  fixture.Send(kVerify, 2, 0, "The selected range was not replaced exactly once.");
  session.End(replacement);
}
}  // namespace

int wmain(int argc, wchar_t** argv) {
  try {
    const HWND window = CreateTestWindow();
    if (argc == 2 && std::wcscmp(argv[1], L"--fixture") == 0) {
      return RunFixture(window);
    }
    CheckClipboardFormats();
    CheckApplicationCopies();
    CheckBrowserPrefetch();
    CheckScintilla(window);
    RunEditorTest(window);
    DestroyWindow(window);
    std::puts("Windows UI Automation checked editor insertion and protections.");
    return 0;
  } catch (const std::exception& error) {
    std::fprintf(stderr, "%s\n", error.what());
    return 1;
  }
}
