#include "editor_target.h"

#include <oleauto.h>

#include <memory>
#include <string_view>

#include "clipboard.h"
#include "editor_control.h"
#include "field_identifier.h"

namespace {
using Microsoft::WRL::ComPtr;

bool IsStandardEdit(HWND hwnd) {
  wchar_t name[256] = {};
  return GetClassNameW(hwnd, name, 256) && editor_control::NativeEdit(name);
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

bool HasKeyboardFocus(IUIAutomationElement* field) {
  BOOL enabled = FALSE;
  BOOL focused = FALSE;
  return SUCCEEDED(field->get_CurrentIsEnabled(&enabled)) && enabled &&
         SUCCEEDED(field->get_CurrentHasKeyboardFocus(&focused)) && focused;
}

bool ScintillaPane(IUIAutomationElement* field, HWND focus) {
  UIA_HWND handle = nullptr;
  ComPtr<IUIAutomationTextPattern> text;
  ComPtr<IUIAutomationValuePattern> value;
  return SUCCEEDED(field->get_CurrentNativeWindowHandle(&handle)) &&
         handle == focus && HasKeyboardFocus(field) && Unprotected(field) &&
         SUCCEEDED(field->GetCurrentPatternAs(UIA_TextPatternId,
                                              IID_PPV_ARGS(&text))) &&
         !text && SUCCEEDED(field->GetCurrentPatternAs(UIA_ValuePatternId,
                                                       IID_PPV_ARGS(&value))) &&
         !value;
}

bool CheckProxy(IUIAutomationElement* field, IUIAutomationTextPattern* text,
                IUIAutomationTextRange* range, bool* hidden) {
  BSTR classes = nullptr;
  const auto status = field->get_CurrentClassName(&classes);
  const bool proxy = classes &&
      IsMonacoInput(std::wstring_view(classes, SysStringLen(classes)));
  SysFreeString(classes);
  if (FAILED(status)) return false;
  if (!proxy) return true;
  // Monaco may expose an empty proxy even for Select All. A manual paste
  // uses its real selection. Never authorize a timeout from a placeholder.
  ComPtr<IUIAutomationTextRange> document;
  int distance = 0;
  if (FAILED(text->get_DocumentRange(&document)) || !document ||
      FAILED(document->CompareEndpoints(TextPatternRangeEndpoint_Start, range,
                                        TextPatternRangeEndpoint_End, &distance)))
    return false;
  *hidden = distance == 0;
  return distance <= 0;
}

bool MayLeaveControl(HWND current) {
  wchar_t type[64] = {};
  if (!GetClassNameW(current, type, 64)) return false;
  if (!_wcsicmp(type, L"Button")) return true;
  EditorTarget other;
  return IsStandardEdit(current) && other.Capture(current) &&
         !other.NativeSelectionActive();
}

bool Editable(IUIAutomationElement* field, IUIAutomationTextRange* range,
              bool group) {
  ComPtr<IUIAutomationValuePattern> value;
  BOOL read_only = TRUE;
  if (SUCCEEDED(field->GetCurrentPatternAs(UIA_ValuePatternId,
                                           IID_PPV_ARGS(&value))) &&
      value) {
    if (FAILED(value->get_CurrentIsReadOnly(&read_only)) || read_only)
      return false;
    if (!group) return true;
  }
  // Browsers expose contenteditable regions as groups. Require an
  // explicitly writable text range even if a group has a Value pattern.
  VARIANT attribute;
  VariantInit(&attribute);
  const auto status =
      range->GetAttributeValue(UIA_IsReadOnlyAttributeId, &attribute);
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

bool EditorTarget::NativeSelection(Offsets* offsets) {
  if (GetWindowLongPtrW(focus_, GWL_STYLE) &
      (ES_READONLY | ES_PASSWORD))
    return false;
  DWORD_PTR result = 0;
  if (!Send(focus_, EM_GETPASSWORDCHAR, 0, 0, &result) || result) return false;
  DWORD start = MAXDWORD;
  DWORD end = MAXDWORD;
  if (!Send(focus_, EM_GETSEL, reinterpret_cast<WPARAM>(&start),
            reinterpret_cast<LPARAM>(&end), &result) ||
      start > end || end == MAXDWORD)
    return false;
  *offsets = {start, end};
  return true;
}

bool EditorTarget::CheckElement(const Element& element, Selection* selection) {
  CONTROLTYPEID type = 0;
  if (FAILED(element->get_CurrentControlType(&type)) || ProtectedId(element.Get()))
    return false;
  if (kind_ == Kind::kScintilla) {
    return type == UIA_PaneControlTypeId &&
           ScintillaPane(element.Get(), focus_) &&
           scintilla_.Check(focus_, &unsupported_);
  }
  const bool group = kind_ == Kind::kAutomation && type == UIA_GroupControlTypeId;
  no_field_ = !group && type != UIA_EditControlTypeId &&
              type != UIA_DocumentControlTypeId &&
              type != UIA_SpinnerControlTypeId && type != UIA_ComboBoxControlTypeId;
  if (no_field_) {
    loading_ = type == UIA_PaneControlTypeId || type == UIA_WindowControlTypeId;
    return false;
  }
  if (!Unprotected(element.Get())) return false;
  // Standard Edit controls own an HWND. GUIThreadInfo and IsWindowEnabled
  // identify that exact control, even if the UIA focus proxy is a parent pane.
  if (kind_ == Kind::kNativeEdit) return true;
  return HasKeyboardFocus(element.Get()) &&
         CheckRange(element.Get(), type, selection);
}

bool EditorTarget::CheckRange(IUIAutomationElement* field, CONTROLTYPEID type,
                              Selection* result) {
  ComPtr<IUIAutomationTextPattern> text;
  ComPtr<IUIAutomationTextRangeArray> selection;
  int count = 0;
  int distance = -1;
  if (FAILED(field->GetCurrentPatternAs(UIA_TextPatternId, IID_PPV_ARGS(&text))))
    return false;
  // Some editors (including Flutter's Windows accessibility bridge) only
  // expose ValuePattern, even for masked inputs. An unverifiable edit is
  // not the same as starting a dictation with no field focused.
  const bool container =
      type == UIA_DocumentControlTypeId || type == UIA_GroupControlTypeId;
  if (!text) {
    no_field_ = container;
    return false;
  }
  if (FAILED(text->GetSelection(&selection)) || !selection ||
      FAILED(selection->get_Length(&count)))
    return false;
  if (count != 1) {
    unsupported_ = count > 1;
    no_field_ = count == 0 && container;
    loading_ = type == UIA_DocumentControlTypeId && no_field_;
    return false;
  }
  auto& range = result->range;
  if (FAILED(selection->GetElement(0, range.ReleaseAndGetAddressOf())) ||
      !range || FAILED(range->CompareEndpoints(
                    TextPatternRangeEndpoint_Start, range.Get(),
                    TextPatternRangeEndpoint_End, &distance)))
    return false;
  if (distance > 0) return false;
  if (!Editable(field, range.Get(), type == UIA_GroupControlTypeId)) {
    no_field_ = container;
    return false;
  }
  return type != UIA_EditControlTypeId ||
         CheckProxy(field, text.Get(), range.Get(), &result->proxy);
}

bool EditorTarget::ReadFocus(Element* element, Selection* selection,
                             Offsets* offsets) {
  if (!focus_ || FocusedControl() != focus_ || !IsWindowEnabled(focus_) ||
      !IsWindowVisible(focus_) || !automation_ ||
      (kind_ == Kind::kNativeEdit && !NativeSelection(offsets)))
    return false;
  auto** destination = element->ReleaseAndGetAddressOf();
  const auto status = kind_ == Kind::kNativeEdit
      ? automation_->ElementFromHandle(focus_, destination)
      : automation_->GetFocusedElement(destination);
  return SUCCEEDED(status) && *element && CheckElement(*element, selection) &&
         FocusedControl() == focus_;
}

bool EditorTarget::Discover(HWND expected, const std::function<bool()>& live) {
  // A first UIA query can activate Chromium or Gecko accessibility and
  // return just the host before the focused text provider exists.
  const auto deadline = GetTickCount64() + 350;
  if (Capture(expected)) return true;
  if (!loading_ || !editor_control::BrowserHost(expected)) return false;
  for (const DWORD delay : {50u, 100u, 150u}) {
    if (!live() || GetTickCount64() + delay > deadline) break;
    Sleep(delay);
    if (!live() || FocusedControl() != expected) break;
    if (Capture(expected)) return true;
    if (!loading_) break;
  }
  return false;
}

bool EditorTarget::Capture(HWND expected) {
  Reset();
  no_field_ = false;
  unsupported_ = false;
  loading_ = false;
  if (!expected || !Connect()) return false;
  focus_ = expected;
  if (IsStandardEdit(focus_)) kind_ = Kind::kNativeEdit;
  else if (scintilla::IsControl(focus_)) kind_ = Kind::kScintilla;
  if (ReadFocus(std::addressof(field_), std::addressof(selection_), &offsets_) &&
      (NeedsPaste() || (Send(focus_, WM_GETTEXTLENGTH, 0, 0, &length_) &&
                        offsets_.second <= length_)) &&
      FocusedControl() == focus_)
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
  Selection observed;
  Offsets current;
  if (!ReadFocus(std::addressof(element), &observed, &current) ||
      observed.proxy != selection_.proxy)
    return false;
  if (kind_ == Kind::kScintilla) return true;  // ReadFocus checked the document.
  if (kind_ == Kind::kNativeEdit) {
    // The edit control itself owns this HWND. Provider elements may be
    // re-created for the same handle. Never use HWND identity for web fields.
    DWORD_PTR count = 0;
    return Send(focus_, WM_GETTEXTLENGTH, 0, 0, &count) && count == length_ &&
           current == offsets_ && FocusedControl() == focus_;
  }
  BOOL same = FALSE;
  if (FAILED(
          automation_->CompareElements(field_.Get(), element.Get(), &same)) ||
      !same)
    return false;
  for (auto endpoint : {TextPatternRangeEndpoint_Start, TextPatternRangeEndpoint_End}) {
    int distance = -1;
    if (FAILED(selection_.range->CompareEndpoints(
            endpoint, observed.range.Get(), endpoint, &distance)) ||
        distance != 0)
      return false;
  }
  return FocusedControl() == focus_;
}

bool EditorTarget::ReturnFocus(HWND current, const std::function<bool()>& live) {
  // Only an Edit with a dedicated HWND can be identified while unfocused.
  // A shared browser HWND can represent a different document or tab.
  if (kind_ != Kind::kNativeEdit || !field_ || !focus_ || focus_ == current ||
      !live() ||
      !IsWindowVisible(focus_) || !IsWindowEnabled(focus_) ||
      GetAncestor(focus_, GA_ROOT) != GetForegroundWindow())
    return false;
  if (!MayLeaveControl(current)) return false;
  Offsets offsets;
  DWORD_PTR length = 0;
  Selection ignored;
  BOOL offscreen = TRUE;
  if (!NativeSelection(&offsets) || offsets != offsets_ ||
      !Send(focus_, WM_GETTEXTLENGTH, 0, 0, &length) || length != length_ ||
      !CheckElement(field_, &ignored) ||
      FAILED(field_->get_CurrentIsOffscreen(&offscreen)) || offscreen ||
      !live() || current != FocusedControl() ||
      GetAncestor(focus_, GA_ROOT) != GetForegroundWindow())
    return false;
  return SUCCEEDED(field_->SetFocus());
}

InsertResult EditorTarget::Insert(ClipboardPaste& paste, const std::wstring& text,
                                  bool use_clipboard,
                                  const std::function<bool()>& live) {
  auto valid = [&] { return live() && Matches() && live(); };
  if (text.empty() || text.size() > 250000 || !valid())
    return InsertResult::kNotSent;
  if (NeedsPaste()) {
    if (!use_clipboard) return InsertResult::kNotSent;
    auto* browser = editor_control::BrowserHost(focus_) ? field_.Get() : nullptr;
    return paste.Send(text, valid, automation_.Get(), browser);
  }
  DWORD_PTR limit = 0;
  Offsets current;
  const auto remaining = length_ - (offsets_.second - offsets_.first);
  if (!Send(focus_, EM_GETLIMITTEXT, 0, 0, &limit) ||
      (limit && remaining + text.size() > limit) || !NativeSelection(&current) ||
      current != offsets_ || FocusedControl() != focus_ || !live())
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
  selection_ = {};
  kind_ = Kind::kAutomation;
  scintilla_ = {};
  offsets_ = {};
  length_ = 0;
}
