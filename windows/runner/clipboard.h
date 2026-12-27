#pragma once

#include <windows.h>

#include <condition_variable>
#include <functional>
#include <memory>
#include <mutex>
#include <string>

#include "insert_result.h"

struct IUIAutomation;
struct IUIAutomationElement;

bool CopyText(HWND owner, const std::wstring& text);

// The editor worker owns one paste at a time. The owner window supplies
// the prepared text when Windows asks for it, without waiting on the worker.
class ClipboardPaste {
 public:
  explicit ClipboardPaste(HWND owner);
  ~ClipboardPaste();
  InsertResult Send(const std::wstring& text,
                    const std::function<bool()>& still_focused,
                    IUIAutomation* client, IUIAutomationElement* browser_field);
  void Finish();
  bool Message(UINT message, WPARAM format);
  void Stop();

 private:
  struct Offer;
  bool Ready();
  void Restore(bool shutdown = false);

  HWND owner_;
  std::mutex mutex_;
  std::condition_variable changed_;
  std::unique_ptr<Offer> offer_;
  bool stopping_ = false;
};
