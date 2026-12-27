#pragma once

#include <windows.h>

#include <array>
#include <cwchar>
#include <optional>

namespace scintilla {
inline bool IsControl(HWND control) {
  wchar_t name[32] = {};
  return GetClassNameW(control, name, 32) && !_wcsicmp(name, L"Scintilla");
}

// Scintilla.h message IDs. These getters take no pointers and return only
// metadata. Index zero is the sole selection permitted below.
enum Message : UINT {
  kLength = 2006, kPosition = 2008, kAnchor = 2009, kAutoComplete = 2102,
  kCodePage = 2137, kReadOnly = 2140, kLines = 2154, kModified = 2159,
  kDocument = 2357, kFocus = 2381, kStatus = 2383, kMode = 2423,
  kSelections = 2570, kVirtualCaret = 2581, kVirtualAnchor = 2583,
  kEmpty = 2650, kUndoPosition = 2798,
};

class Query {
 public:
  explicit Query(HWND control) : control_(control) {}

  std::optional<DWORD_PTR> Read(Message message) const {
    const auto now = GetTickCount64();
    DWORD_PTR result = 0;
    if (now >= deadline_ ||
        !SendMessageTimeoutW(control_, message, 0, 0,
                             SMTO_ABORTIFHUNG | SMTO_BLOCK | SMTO_ERRORONEXIT,
                             static_cast<UINT>(deadline_ - now), &result))
      return std::nullopt;
    return result;
  }

  bool SingleRange(bool* unsupported) const {
    const auto count = Read(kSelections);
    const auto mode = Read(kMode);
    if (!count || !mode) return false;
    *unsupported = *count != 1 || *mode != 0;
    return !*unsupported && Read(kVirtualCaret) == 0 && Read(kVirtualAnchor) == 0;
  }

 private:
  const HWND control_;
  const ULONGLONG deadline_ = GetTickCount64() + 350;
};

class Caret {
 public:
  bool Check(HWND control, bool* unsupported) {
    if (!IsControl(control)) return false;
    const Query query(control);
    // A single window can switch documents without a focus event. Keep
    // the document token opaque. Never dereference it or send it back.
    const auto document = query.Read(kDocument);
    if (!document || !*document || query.Read(kFocus) != 1 ||
        query.Read(kReadOnly) != 0 || query.Read(kCodePage) != CP_UTF8 ||
        query.Read(kAutoComplete) != 0 || !query.SingleRange(unsupported))
      return false;
    const auto current = ReadSnapshot(query, *document);
    if (!current || query.Read(kDocument) != document) return false;
    if (!bound_) bound_ = current;
    return bound_ == current;
  }

 private:
  using Snapshot = std::array<DWORD_PTR, 7>;

  static std::optional<Snapshot> ReadSnapshot(const Query& query, DWORD_PTR doc) {
    const auto length = query.Read(kLength);
    const auto position = query.Read(kPosition);
    const auto anchor = query.Read(kAnchor);
    const auto lines = query.Read(kLines);
    const auto modified = query.Read(kModified);
    const auto undo = query.Read(kUndoPosition);
    if (!length || !position || !anchor || !lines || !*lines || !modified || !undo ||
        *position > *length || *anchor > *length ||
        query.Read(kEmpty) != (*anchor == *position ? 1u : 0u) ||
        query.Read(kStatus) != 0)
      return std::nullopt;
    return Snapshot{doc, *length, *position, *anchor, *lines, *modified, *undo};
  }

  std::optional<Snapshot> bound_;
};
}  // namespace scintilla
