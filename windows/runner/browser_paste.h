#pragma once

#include <windows.h>

#include <uiautomationclient.h>
#include <wrl/client.h>

#include <atomic>
#include <chrono>
#include <condition_variable>
#include <mutex>

namespace paste {
// A browser can read the clipboard before its renderer handles Ctrl+V.
// Subscribe only to the verified element's text-change event. The event
// carries no text. Late callbacks retain only this one-shot signal.
class BrowserEdit final : public IUIAutomationEventHandler {
 public:
  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID id, void** result) override {
    if (!result) return E_POINTER;
    *result = nullptr;
    if (id != __uuidof(IUnknown) && id != __uuidof(IUIAutomationEventHandler))
      return E_NOINTERFACE;
    *result = static_cast<IUIAutomationEventHandler*>(this);
    AddRef();
    return S_OK;
  }

  ULONG STDMETHODCALLTYPE AddRef() override { return ++refs_; }

  ULONG STDMETHODCALLTYPE Release() override {
    const auto remaining = --refs_;
    if (!remaining) delete this;
    return remaining;
  }

  HRESULT STDMETHODCALLTYPE HandleAutomationEvent(IUIAutomationElement*,
                                                 EVENTID id) override {
    if (id == UIA_Text_TextChangedEventId) {
      std::lock_guard<std::mutex> guard(mutex_);
      if (rendered_) Wake();
    }
    return S_OK;
  }

  void Rendered() {
    std::lock_guard<std::mutex> guard(mutex_);
    rendered_ = true;
  }

  void Cancel() {
    std::lock_guard<std::mutex> guard(mutex_);
    Wake();
  }

  bool WaitUntil(std::chrono::steady_clock::time_point deadline) {
    std::unique_lock<std::mutex> guard(mutex_);
    return changed_.wait_until(guard, deadline, [this] { return done_; });
  }

 private:
  void Wake() {
    done_ = true;
    changed_.notify_one();
  }

  std::atomic<ULONG> refs_{1};
  std::mutex mutex_;
  std::condition_variable changed_;
  bool rendered_ = false;
  bool done_ = false;
};

// Register and remove on the same automation worker. When a provider
// lacks this event, the normal clipboard deadline still bounds the wait.
class BrowserPaste {
 public:
  BrowserPaste(IUIAutomation* client, IUIAutomationElement* field) {
    edit_.Attach(new BrowserEdit());
    if (SUCCEEDED(client->AddAutomationEventHandler(
            UIA_Text_TextChangedEventId, field, TreeScope_Element, nullptr,
            edit_.Get()))) {
      client_ = client;
      field_ = field;
    }
  }

  ~BrowserPaste() {
    if (client_)
      client_->RemoveAutomationEventHandler(UIA_Text_TextChangedEventId,
                                             field_.Get(), edit_.Get());
  }

  BrowserPaste(const BrowserPaste&) = delete;
  BrowserPaste& operator=(const BrowserPaste&) = delete;

  BrowserEdit* signal() const { return edit_.Get(); }

 private:
  Microsoft::WRL::ComPtr<BrowserEdit> edit_;
  Microsoft::WRL::ComPtr<IUIAutomation> client_;
  Microsoft::WRL::ComPtr<IUIAutomationElement> field_;
};
}  // namespace paste
