#pragma once

#include <windows.h>

#include <map>
#include <optional>
#include <set>

namespace paste {
struct PrivacyFormats {
  const UINT exclude =
      RegisterClipboardFormatW(L"ExcludeClipboardContentFromMonitorProcessing");
  const UINT history = RegisterClipboardFormatW(L"CanIncludeInClipboardHistory");
  const UINT cloud = RegisterClipboardFormatW(L"CanUploadToCloudClipboard");
  const UINT ignore = RegisterClipboardFormatW(L"Clipboard Viewer Ignore");
};

inline const PrivacyFormats& Privacy() {
  static const PrivacyFormats formats;
  return formats;
}

enum class Extra { kUnsupported, kBytes, kOle, kTextAlias, kSource };
enum class Storage { kContent, kOrigin };
using ClipboardPlan = std::map<UINT, Storage>;

inline Extra ApplicationFormat(UINT format) {
  if (format < 0xc000) return Extra::kUnsupported;
  wchar_t name[128] = {};
  if (!GetClipboardFormatNameW(format, name, 128)) return Extra::kUnsupported;
  // Only short, exact names. A truncated longer name cannot match.
  constexpr struct {
    const wchar_t* name;
    Extra kind;
  } known[] = {
      {L"PNG", Extra::kBytes},
      {L"image/png", Extra::kBytes},
      {L"JFIF", Extra::kBytes},
      {L"HTML Format", Extra::kBytes},
      {L"text/html", Extra::kBytes},
      {L"text/_moz_htmlcontext", Extra::kBytes},
      {L"text/_moz_htmlinfo", Extra::kBytes},
      {L"Rich Text Format", Extra::kBytes},
      {L"DataObject", Extra::kOle},
      {L"Ole Private Data", Extra::kOle},
      {L"System.String", Extra::kTextAlias},
      {L"Chromium internal source RFH token", Extra::kSource},
      {L"Chromium internal source URL", Extra::kSource},
      {L"text/x-moz-url-priv", Extra::kSource},
  };
  for (const auto& entry : known) {
    if (_wcsicmp(name, entry.name) == 0) return entry.kind;
  }
  return Extra::kUnsupported;
}

// Inspect the whole offer before requesting data. An empty plan means
// nothing to save or restore. A missing plan forbids automatic replacement.
class ClipboardFormats {
 public:
  bool Include(UINT format) {
    switch (format) {
      case CF_UNICODETEXT:
      case CF_TEXT:
      case CF_OEMTEXT:
        wanted_.emplace(CF_UNICODETEXT, Storage::kContent);
        return true;
      case CF_LOCALE:
        requires_text_ = true;
        return true;
      case CF_BITMAP:
      case CF_DIB:
      case CF_DIBV5:
        if (!bitmap_ || bitmap_ == CF_BITMAP) bitmap_ = format;
        return true;
      default:
        return Registered(format);
    }
  }

  std::optional<ClipboardPlan> Plan(bool (*excluded)(UINT)) const {
    const bool text = wanted_.count(CF_UNICODETEXT) != 0;
    if (requires_text_ && !text) return std::nullopt;
    if (private_ || !flags_.empty()) {
      if (!text || bitmap_ || wanted_.size() != 1) return std::nullopt;
      if (private_) return ClipboardPlan{};
      // Unlike the exclusion marker, a history or cloud flag can also
      // explicitly opt in. Never discard an ordinary copy on that basis.
      for (const auto flag : flags_) {
        if (excluded(flag)) return ClipboardPlan{};
      }
      return std::nullopt;
    }
    if ((ole_ || !sources_.empty()) && wanted_.empty() && !bitmap_)
      return std::nullopt;
    auto plan = wanted_;
    // Keep browser origin metadata only for ordinary, restorable copies.
    for (const auto source : sources_) plan.emplace(source, Storage::kOrigin);
    // Let Windows synthesize DIB bytes. Never GlobalLock a GDI handle.
    if (bitmap_)
      plan.emplace(bitmap_ == CF_BITMAP ? CF_DIB : bitmap_, Storage::kContent);
    return plan;
  }

 private:
  bool Registered(UINT format) {
    const auto& hints = Privacy();
    if (format == hints.exclude || format == hints.ignore) {
      private_ = true;
    } else if (format == hints.history || format == hints.cloud) {
      flags_.insert(format);
    } else {
      return Application(format);
    }
    return true;
  }

  bool Application(UINT format) {
    switch (ApplicationFormat(format)) {
      case Extra::kBytes:
        wanted_.emplace(format, Storage::kContent);
        return true;
      case Extra::kOle:
        // OLE owns these bookkeeping objects. Never copy their handles.
        ole_ = true;
        return true;
      case Extra::kTextAlias:
        requires_text_ = true;
        return true;
      case Extra::kSource:
        sources_.insert(format);
        return true;
      default:
        return false;
    }
  }

  ClipboardPlan wanted_;
  std::set<UINT> flags_;
  std::set<UINT> sources_;
  UINT bitmap_ = 0;
  bool requires_text_ = false;
  bool ole_ = false;
  bool private_ = false;
};
}  // namespace paste
