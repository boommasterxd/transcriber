#pragma once

#include <windows.h>

#include <uiautomationclient.h>
#include <wrl/client.h>

#include <functional>
#include <string>
#include <utility>

#include "insert_result.h"
#include "scintilla_caret.h"

class ClipboardPaste;

// This type, including every UI Automation interface, lives on the editor MTA.
class EditorTarget {
 public:
  // Only for initial discovery. A stop or confirmation must bind immediately.
  bool Discover(HWND expected, const std::function<bool()>& live);
  bool Capture(HWND expected);
  bool Matches();
  HMONITOR FieldMonitor() const;
  bool UnsupportedSelection() const { return unsupported_; }
  bool RequiresGesture() const { return selection_.proxy; }
  bool NativeSelectionActive() const { return offsets_.first != offsets_.second; }
  bool NoField() const { return no_field_; }
  bool NeedsPaste() const { return kind_ != Kind::kNativeEdit; }
  bool ReturnFocus(HWND current, const std::function<bool()>& live);
  InsertResult Insert(ClipboardPaste& paste, const std::wstring& text,
                      bool use_clipboard, const std::function<bool()>& live);
  void Reset();

 private:
  enum class Kind { kAutomation, kNativeEdit, kScintilla };
  using Element = Microsoft::WRL::ComPtr<IUIAutomationElement>;
  using Offsets = std::pair<DWORD, DWORD>;
  struct Selection {
    Microsoft::WRL::ComPtr<IUIAutomationTextRange> range;
    bool proxy = false;
  };

  bool Connect();
  bool ReadFocus(Element* element, Selection* selection, Offsets* offsets);
  bool CheckElement(const Element& element, Selection* selection);
  bool CheckRange(IUIAutomationElement* field, CONTROLTYPEID type,
                  Selection* result);
  bool NativeSelection(Offsets* offsets);

  Microsoft::WRL::ComPtr<IUIAutomation2> automation_;
  HWND focus_ = nullptr;
  Element field_;
  Selection selection_;
  bool unsupported_ = false;
  bool no_field_ = false;
  bool loading_ = false;
  Kind kind_ = Kind::kAutomation;
  scintilla::Caret scintilla_;
  Offsets offsets_{};
  DWORD_PTR length_ = 0;
};

HWND FocusedControl();
