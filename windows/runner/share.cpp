#include "share.h"

#include <roapi.h>
#include <shobjidl.h>
#include <windows.applicationmodel.datatransfer.h>
#include <wrl/client.h>
#include <wrl/wrappers/corewrappers.h>

#include <atomic>
#include <utility>

namespace {
namespace Transfer = ABI::Windows::ApplicationModel::DataTransfer;
using Microsoft::WRL::ComPtr;
using Microsoft::WRL::Wrappers::HStringReference;
using Handler = ABI::Windows::Foundation::ITypedEventHandler<
    Transfer::DataTransferManager*, Transfer::DataRequestedEventArgs*>;
constexpr UINT_PTR kExpire = 0x4161;

// DataRequested can arrive after ShowShareUIForWindow returns. Hold one
// bounded draft until the request is satisfied, replaced or expires.
class TextRequest final : public Handler {
 public:
  TextRequest(std::wstring text, std::wstring title)
      : text_(std::move(text)), title_(std::move(title)) {}

  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** object) override {
    if (!object) return E_POINTER;
    *object = nullptr;
    if (iid != IID_IUnknown && iid != __uuidof(Handler)) return E_NOINTERFACE;
    *object = static_cast<Handler*>(this);
    AddRef();
    return S_OK;
  }

  ULONG STDMETHODCALLTYPE AddRef() override { return ++refs_; }
  ULONG STDMETHODCALLTYPE Release() override {
    const auto remaining = --refs_;
    if (!remaining) delete this;
    return remaining;
  }

  HRESULT STDMETHODCALLTYPE
  Invoke(Transfer::IDataTransferManager*,
         Transfer::IDataRequestedEventArgs* args) override {
    if (consumed_.exchange(true)) return E_ABORT;
    ComPtr<Transfer::IDataRequest> request;
    ComPtr<Transfer::IDataPackage> data;
    ComPtr<Transfer::IDataPackagePropertySet> properties;
    const auto text = std::move(text_);
    const auto title = std::move(title_);
    if (!args || FAILED(args->get_Request(&request)) || !request ||
        FAILED(request->get_Data(&data)) || !data ||
        FAILED(data->get_Properties(&properties)) || !properties ||
        FAILED(properties->put_Title(HStringReference(title.c_str()).Get())))
      return E_FAIL;
    return data->SetText(HStringReference(text.c_str()).Get());
  }

 private:
  std::atomic<ULONG> refs_{1};
  std::atomic_bool consumed_{false};
  std::wstring text_;
  std::wstring title_;
};
}  // namespace

class Share::Session {
 public:
  ~Session() {
    if (registered_) manager_->remove_DataRequested(token_);
  }

  bool Show(HWND window, std::wstring text, std::wstring title) {
    ComPtr<IDataTransferManagerInterop> interop;
    const auto result = RoGetActivationFactory(
        HStringReference(
            L"Windows.ApplicationModel.DataTransfer.DataTransferManager")
            .Get(),
        IID_PPV_ARGS(&interop));
    if (FAILED(result) || !interop ||
        FAILED(interop->GetForWindow(window, IID_PPV_ARGS(&manager_))) ||
        !manager_)
      return false;
    ComPtr<Handler> handler;
    handler.Attach(new TextRequest(std::move(text), std::move(title)));
    registered_ =
        SUCCEEDED(manager_->add_DataRequested(handler.Get(), &token_));
    return registered_ && SUCCEEDED(interop->ShowShareUIForWindow(window));
  }

 private:
  bool registered_ = false;
  EventRegistrationToken token_{};
  ComPtr<Transfer::IDataTransferManager> manager_;
};

Share::Share(HWND window) : window_(window) {}

Share::~Share() { KillTimer(window_, kExpire); }

bool Share::Show(std::wstring text, std::wstring title) {
  if (text.empty()) return false;
  session_.reset();
  if (title.empty()) title = L"Transcriber";
  auto session = std::make_unique<Session>();
  if (!SetTimer(window_, kExpire, 60000, nullptr)) return false;
  if (!session->Show(window_, std::move(text), std::move(title))) {
    KillTimer(window_, kExpire);
    return false;
  }
  session_ = std::move(session);
  return true;
}

bool Share::Message(UINT message, WPARAM wparam) {
  if (message != WM_TIMER || wparam != kExpire) return false;
  KillTimer(window_, kExpire);
  session_.reset();
  return true;
}
