#include <windows.h>
// Instantiate the MSAA property GUIDs from oleacc.h in this translation unit.
#include <initguid.h>

#include "pill_accessibility.h"

#include <utility>

namespace {
// MSAA property methods take a DWORD, while NotifyWinEvent expects a LONG.
constexpr DWORD kClientObject = static_cast<DWORD>(OBJID_CLIENT);
}  // namespace

void PillAccessibility::Update(HWND window, std::wstring description) {
  if (!window || description == description_) return;
  if (description.empty()) {
    Clear(window);
    return;
  }
  if (!properties_ &&
      FAILED(CoCreateInstance(CLSID_CAccPropServices, nullptr, CLSCTX_INPROC_SERVER,
                              IID_PPV_ARGS(properties_.GetAddressOf())))) {
    return;
  }
  if (FAILED(properties_->SetHwndPropStr(window, kClientObject, CHILDID_SELF,
                                         PROPID_ACC_DESCRIPTION,
                                         description.c_str()))) {
    Clear(window);
    return;
  }
  description_ = std::move(description);
  NotifyWinEvent(EVENT_OBJECT_DESCRIPTIONCHANGE, window, OBJID_CLIENT,
                 CHILDID_SELF);
}

void PillAccessibility::Clear(HWND window) {
  if (!properties_ || !window) return;
  const MSAAPROPID property = PROPID_ACC_DESCRIPTION;
  properties_->ClearHwndProps(window, kClientObject, CHILDID_SELF, &property, 1);
  description_.clear();
  properties_.Reset();
  NotifyWinEvent(EVENT_OBJECT_DESCRIPTIONCHANGE, window, OBJID_CLIENT,
                 CHILDID_SELF);
}
