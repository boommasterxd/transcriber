#pragma once

#include <windows.h>

#include <uiautomationclient.h>
#include <wrl/client.h>

#include <functional>
#include <string>

#include "insert_result.h"

// This type, including every UI Automation interface, lives on the editor MTA.
class EditorTarget {
 public:
  bool Capture(HWND expected);
  bool Matches();
  HMONITOR FieldMonitor() const;
  bool HasSelection() const { return selected_; }
  bool NoField() const { return no_field_; }
  bool NeedsPaste() const { return !native_; }
  bool ReturnFocus(HWND current, const std::function<bool()>& live);
  InsertResult Insert(HWND owner, const std::wstring& text, bool use_clipboard,
                      const std::function<bool()>& live);
  void Reset();
  void FinishPaste();

 private:
  using Element = Microsoft::WRL::ComPtr<IUIAutomationElement>;
  using Range = Microsoft::WRL::ComPtr<IUIAutomationTextRange>;

  bool Connect();
  bool ReadFocus(Element* element, Range* range, DWORD* offset);
  bool CheckElement(const Element& element, Range* range);
  bool NativeCaret(DWORD* position);

  Microsoft::WRL::ComPtr<IUIAutomation2> automation_;
  std::function<void()> restore_;
  HWND focus_ = nullptr;
  Element field_;
  Range caret_;
  bool selected_ = false;
  bool no_field_ = false;
  bool native_ = false;
  DWORD offset_ = 0;
  DWORD_PTR length_ = 0;
};

HWND FocusedControl();
