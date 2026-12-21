#include "editor_target.h"

#include <oleauto.h>

#include <memory>
#include <string_view>

#include "clipboard.h"
#include "field_identifier.h"

namespace {
using Microsoft::WRL::ComPtr;

bool IsStandardEdit(HWND hwnd) {
  wchar_t name[64] = {};
  if (!GetClassNameW(hwnd, name, 64)) return false;
  for (const auto* type : {L"Edit", L"RichEdit20W", L"RICHEDIT50W",
                           L"RichEditD2D", L"RichEditD2DPT"}) {
    if (!_wcsicmp(name, type)) return true;
  }
  return false;
}

bool Unprotected(IUIAutomationElement* field) {
  VARIANT password;
  VariantInit(&password);
  const auto status = field->GetCurrentPropertyValueEx(UIA_IsPasswordPropertyId,
                                                       TRUE, &password);
  const bool allowed = SUCCEEDED(status) && password.vt == VT_BOOL &&
                       password.boolVal == VARIANT_FALSE;
  VariantClear(&password);
  return allowed;
}

bool ProtectedId(IUIAutomationElement* field) {
  BSTR id = nullptr;
  const auto status = field->get_CurrentAutomationId(&id);
  const bool block = SUCCEEDED(status) && id &&
                     ProtectedFieldId(std::wstring_view(id, SysStringLen(id)));
  SysFreeString(id);
  return block;
}

bool IsSupportedField(IUIAutomationElement* field, bool* no_field) {
  CONTROLTYPEID type = 0;
  if (FAILED(field->get_CurrentControlType(&type)) || ProtectedId(field))
    return false;
  *no_field = type != UIA_EditControlTypeId && type != UIA_DocumentControlTypeId &&
              type != UIA_SpinnerControlTypeId && type != UIA_ComboBoxControlTypeId;
  return !*no_field && Unprotected(field);
}

bool HasKeyboardFocus(IUIAutomationElement* field) {
  BOOL enabled = FALSE;
  BOOL focused = FALSE;
  return SUCCEEDED(field->get_CurrentIsEnabled(&enabled)) && enabled &&
         SUCCEEDED(field->get_CurrentHasKeyboardFocus(&focused)) && focused;
}

bool MayLeaveControl(HWND current) {
  wchar_t type[64] = {};
  if (!GetClassNameW(current, type, 64)) return false;
  if (!_wcsicmp(type, L"Button")) return true;
  EditorTarget other;
  return IsStandardEdit(current) && other.Capture(current);
}

bool Editable(IUIAutomationElement* field, IUIAutomationTextRange* caret) {
  ComPtr<IUIAutomationValuePattern> value;
  BOOL read_only = TRUE;
  if (SUCCEEDED(field->GetCurrentPatternAs(UIA_ValuePatternId,
                                           IID_PPV_ARGS(&value))) &&
      value) {
    return SUCCEEDED(value->get_CurrentIsReadOnly(&read_only)) && !read_only;
  }
  VARIANT attribute;
  VariantInit(&attribute);
  const auto status =
      caret->GetAttributeValue(UIA_IsReadOnlyAttributeId, &attribute);
  const bool allowed = SUCCEEDED(status) && attribute.vt == VT_BOOL &&
                       attribute.boolVal == VARIANT_FALSE;
  VariantClear(&attribute);
  return allowed;
}

bool Send(HWND target, UINT message, WPARAM wparam, LPARAM lparam,
          DWORD_PTR* result) {
  return SendMessageTimeoutW(target, message, wparam, lparam,
                             SMTO_ABORTIFHUNG | SMTO_BLOCK | SMTO_ERRORONEXIT,
                             350, result) != 0;
}
}  // namespace

HWND FocusedControl() {
  GUITHREADINFO info{};
  info.cbSize = sizeof(info);
  HWND foreground = GetForegroundWindow();
  DWORD pid = 0;
  const auto thread = GetWindowThreadProcessId(foreground, &pid);
  if (!thread || pid == GetCurrentProcessId() ||
      !GetGUIThreadInfo(thread, &info) || info.hwndActive != foreground ||
      !info.hwndFocus || info.flags & (GUI_INMENUMODE | GUI_INMOVESIZE))
    return nullptr;
  return info.hwndFocus;
}

bool EditorTarget::Connect() {
  if (automation_) return true;
  if (FAILED(CoCreateInstance(__uuidof(CUIAutomation8), nullptr,
                              CLSCTX_INPROC_SERVER,
                              IID_PPV_ARGS(&automation_)))) {
    return false;
  }
  automation_->put_ConnectionTimeout(550);
  automation_->put_TransactionTimeout(550);
  return true;
}

bool EditorTarget::NativeCaret(DWORD* position) {
  if (GetWindowLongPtrW(focus_, GWL_STYLE) &
      (ES_READONLY | ES_PASSWORD))
    return false;
  DWORD_PTR result = 0;
  if (!Send(focus_, EM_GETPASSWORDCHAR, 0, 0, &result) || result) return false;
  DWORD start = MAXDWORD;
  DWORD end = MAXDWORD;
  if (!Send(focus_, EM_GETSEL, reinterpret_cast<WPARAM>(&start),
            reinterpret_cast<LPARAM>(&end), &result) ||
      start == MAXDWORD || end == MAXDWORD)
    return false;
  selected_ = start != end;
  if (selected_) return false;
  *position = start;
  return true;
}

bool EditorTarget::CheckElement(const Element& element, Range* range) {
  if (!IsSupportedField(element.Get(), &no_field_)) return false;
  // Standard Edit controls own an HWND. GUIThreadInfo and IsWindowEnabled
  // identify that exact control, even if the UIA focus proxy is a parent pane.
  if (native_) return true;
  if (!HasKeyboardFocus(element.Get())) return false;
  ComPtr<IUIAutomationTextPattern> text;
  ComPtr<IUIAutomationTextRangeArray> selection;
  int count = 0;
  int distance = -1;
  const bool checked = SUCCEEDED(element->GetCurrentPatternAs(UIA_TextPatternId,
                                                IID_PPV_ARGS(&text))) &&
         text && SUCCEEDED(text->GetSelection(&selection)) && selection &&
         SUCCEEDED(selection->get_Length(&count)) && count == 1 &&
         SUCCEEDED(selection->GetElement(0, range->ReleaseAndGetAddressOf())) &&
         *range &&
         SUCCEEDED((*range)->CompareEndpoints(
             TextPatternRangeEndpoint_Start, range->Get(),
             TextPatternRangeEndpoint_End, &distance));
  selected_ = checked && distance != 0;
  if (selected_) return false;
  if (checked && Editable(element.Get(), range->Get())) return true;
  no_field_ = checked || !text || count == 0;
  return false;
}

bool EditorTarget::ReadFocus(Element* element, Range* range, DWORD* offset) {
  if (!focus_ || FocusedControl() != focus_ || !IsWindowEnabled(focus_) ||
      !IsWindowVisible(focus_) || !automation_ ||
      (native_ && !NativeCaret(offset)))
    return false;
  auto** destination = element->ReleaseAndGetAddressOf();
  const auto status = native_
                          ? automation_->ElementFromHandle(focus_, destination)
                          : automation_->GetFocusedElement(destination);
  return SUCCEEDED(status) && *element && CheckElement(*element, range) &&
         FocusedControl() == focus_;
}

bool EditorTarget::Capture(HWND expected) {
  Reset();
  no_field_ = false;
  selected_ = false;
  if (!expected || !Connect()) return false;
  focus_ = expected;
  native_ = IsStandardEdit(focus_);
  if (native_ && !Send(focus_, WM_GETTEXTLENGTH, 0, 0, &length_)) {
    Reset();
    return false;
  }
  if (ReadFocus(std::addressof(field_), std::addressof(caret_), &offset_))
    return true;
  Reset();
  return false;
}

HMONITOR EditorTarget::FieldMonitor() const {
  // A browser can share one HWND across the toolbar and the entire page.
  // UI Automation reports the actual field bounds in physical screen pixels.
  if (!field_ || !focus_ || FocusedControl() != focus_) return nullptr;
  RECT rect{};
  if (SUCCEEDED(field_->get_CurrentBoundingRectangle(&rect)) &&
      !IsRectEmpty(&rect)) {
    if (auto monitor = MonitorFromRect(&rect, MONITOR_DEFAULTTONULL))
      return monitor;
  }
  return MonitorFromWindow(focus_, MONITOR_DEFAULTTONEAREST);
}

bool EditorTarget::Matches() {
  if (!field_) return false;
  Element element;
  Range range;
  DWORD position = 0;
  if (!ReadFocus(std::addressof(element), std::addressof(range), &position))
    return false;
  if (native_) {
    // The edit control itself owns this HWND. Provider elements may be
    // re-created for the same handle. Never use HWND identity for web fields.
    DWORD_PTR count = 0;
    return Send(focus_, WM_GETTEXTLENGTH, 0, 0, &count) && count == length_ &&
           position == offset_ && FocusedControl() == focus_;
  }
  BOOL same = FALSE;
  if (FAILED(
          automation_->CompareElements(field_.Get(), element.Get(), &same)) ||
      !same)
    return false;
  int distance = -1;
  return SUCCEEDED(caret_->CompareEndpoints(
             TextPatternRangeEndpoint_Start, range.Get(),
             TextPatternRangeEndpoint_Start, &distance)) &&
         distance == 0 && FocusedControl() == focus_;
}

bool EditorTarget::ReturnFocus(HWND current, const std::function<bool()>& live) {
  // Only an Edit with a dedicated HWND can be identified while unfocused.
  // A shared browser HWND can represent a different document or tab.
  if (!native_ || !field_ || !focus_ || focus_ == current || !live() ||
      !IsWindowVisible(focus_) || !IsWindowEnabled(focus_) ||
      GetAncestor(focus_, GA_ROOT) != GetForegroundWindow())
    return false;
  if (!MayLeaveControl(current)) return false;
  DWORD offset = 0;
  DWORD_PTR length = 0;
  Range ignored;
  BOOL offscreen = TRUE;
  if (!NativeCaret(&offset) || offset != offset_ ||
      !Send(focus_, WM_GETTEXTLENGTH, 0, 0, &length) || length != length_ ||
      !CheckElement(field_, &ignored) ||
      FAILED(field_->get_CurrentIsOffscreen(&offscreen)) || offscreen ||
      !live() || current != FocusedControl() ||
      GetAncestor(focus_, GA_ROOT) != GetForegroundWindow())
    return false;
  return SUCCEEDED(field_->SetFocus());
}

void EditorTarget::FinishPaste() {
  if (restore_) restore_();
  restore_ = nullptr;
}

InsertResult EditorTarget::Insert(HWND owner, const std::wstring& text,
                                  bool use_clipboard,
                                  const std::function<bool()>& live) {
  auto valid = [&] { return live() && Matches() && live(); };
  if (text.empty() || text.size() > 250000 || !valid())
    return InsertResult::kNotSent;
  if (!native_)
    return use_clipboard ? PasteText(owner, text, valid, restore_)
                         : InsertResult::kNotSent;
  DWORD_PTR limit = 0;
  DWORD position = 0;
  if (!Send(focus_, EM_GETLIMITTEXT, 0, 0, &limit) ||
      (limit && length_ + text.size() > limit) || !NativeCaret(&position) ||
      position != offset_ || FocusedControl() != focus_ || !live())
    return InsertResult::kNotSent;
  DWORD_PTR ignored = 0;
  if (Send(focus_, EM_REPLACESEL, TRUE,
           reinterpret_cast<LPARAM>(text.c_str()), &ignored))
    return InsertResult::kInserted;
  // The receiving window may have handled a message before a timeout.
  return InsertResult::kUncertain;
}

void EditorTarget::Reset() {
  focus_ = nullptr;
  field_.Reset();
  caret_.Reset();
  native_ = false;
  offset_ = 0;
  length_ = 0;
}
