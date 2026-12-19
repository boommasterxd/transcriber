#include "clipboard.h"

#include <cstring>
#include <memory>
#include <set>
#include <type_traits>
#include <utility>
#include <vector>

namespace {
constexpr SIZE_T kMaximumBytes = 8 * 1024 * 1024;

class Clipboard {
 public:
  explicit Clipboard(HWND owner) : open_(OpenClipboard(owner) != FALSE) {}
  ~Clipboard() {
    if (open_) CloseClipboard();
  }
  explicit operator bool() const { return open_; }

 private:
  bool open_;
};

struct Free {
  void operator()(HGLOBAL memory) const { GlobalFree(memory); }
};
using Block = std::unique_ptr<std::remove_pointer_t<HGLOBAL>, Free>;
using Selection = std::vector<std::pair<UINT, Block>>;

Block Duplicate(const void* data, SIZE_T length) {
  Block memory(GlobalAlloc(GMEM_MOVEABLE | GMEM_ZEROINIT, length));
  if (!memory) return {};
  void* destination = GlobalLock(memory.get());
  if (!destination) return {};
  std::memcpy(destination, data, length);
  GlobalUnlock(memory.get());
  return memory;
}

bool Publish(UINT format, Block memory) {
  if (!memory || !SetClipboardData(format, memory.get())) return false;
  memory.release();  // Ownership passed to Windows.
  return true;
}

bool Set(UINT format, const void* data, SIZE_T length) {
  return Publish(format, Duplicate(data, length));
}

bool Write(const std::wstring& value) {
  return Set(CF_UNICODETEXT, value.c_str(),
             (value.size() + 1) * sizeof(wchar_t));
}

bool ByteFormat(UINT format) {
  if (format < 0xc000) return false;
  wchar_t name[64] = {};
  if (!GetClipboardFormatNameW(format, name, 64)) return false;
  for (const auto* known : {L"PNG", L"image/png", L"JFIF", L"HTML Format",
                            L"Rich Text Format"}) {
    if (_wcsicmp(name, known) == 0) return true;
  }
  return false;
}

// Inspect all names before requesting data. Windows can synthesize DIB bytes
// for CF_BITMAP. Never GlobalLock a GDI handle, file drop or private object.
bool Formats(std::set<UINT>& wanted) {
  UINT format = 0;
  UINT bitmap = 0;
  bool locale = false;
  for (;;) {
    SetLastError(ERROR_SUCCESS);
    format = EnumClipboardFormats(format);
    if (!format) break;
    switch (format) {
      case CF_UNICODETEXT:
      case CF_TEXT:
      case CF_OEMTEXT:
        wanted.insert(CF_UNICODETEXT);
        break;
      case CF_LOCALE:
        locale = true;
        break;
      case CF_BITMAP:
      case CF_DIB:
      case CF_DIBV5:
        if (!bitmap || bitmap == CF_BITMAP) bitmap = format;
        break;
      default:
        if (!ByteFormat(format)) return false;
        wanted.insert(format);
    }
  }
  if (GetLastError() != ERROR_SUCCESS) return false;
  if (bitmap) wanted.insert(bitmap == CF_BITMAP ? CF_DIB : bitmap);
  return !locale || wanted.count(CF_UNICODETEXT) != 0;
}

SIZE_T TextBytes(const void* data, SIZE_T size) {
  if (size > kMaximumBytes || size % sizeof(wchar_t)) return 0;
  const auto limit = size / sizeof(wchar_t);
  const auto length = wcsnlen(static_cast<const wchar_t*>(data), limit);
  return length < limit ? (length + 1) * sizeof(wchar_t) : 0;
}

// Preallocate every restoration block before EmptyClipboard. Keep both PNG
// and DIB when offered, so applications can choose a compatible format.
bool Snapshot(Selection& previous) {
  std::set<UINT> wanted;
  if (!Formats(wanted)) return false;
  SIZE_T remaining = 64 * 1024 * 1024;
  for (const auto format : wanted) {
    HGLOBAL handle = static_cast<HGLOBAL>(GetClipboardData(format));
    if (!handle) return false;
    auto size = GlobalSize(handle);
    if (!size || size > remaining) return false;
    const void* data = GlobalLock(handle);
    if (!data) return false;
    if (format == CF_UNICODETEXT) size = TextBytes(data, size);
    auto block = size ? Duplicate(data, size) : Block{};
    GlobalUnlock(handle);
    if (!block) return false;
    previous.emplace_back(format, std::move(block));
    remaining -= size;
  }
  return true;
}

UINT TemporaryFormat() {
  static const UINT format =
      RegisterClipboardFormatW(L"ExcludeClipboardContentFromMonitorProcessing");
  return format;
}

bool StillOurs(HWND owner, DWORD sequence) {
  return GetClipboardOwner() == owner &&
         IsClipboardFormatAvailable(TemporaryFormat()) &&
         GetClipboardSequenceNumber() == sequence;
}

bool PrivateText(const std::wstring& text) {
  const UINT exclude = TemporaryFormat();
  const UINT history =
      RegisterClipboardFormatW(L"CanIncludeInClipboardHistory");
  const UINT cloud = RegisterClipboardFormatW(L"CanUploadToCloudClipboard");
  const DWORD no = 0;
  return exclude && history && cloud && Set(exclude, &no, sizeof(no)) &&
         Set(history, &no, sizeof(no)) && Set(cloud, &no, sizeof(no)) &&
         Write(text);
}

void Restore(Selection& previous) {
  if (!EmptyClipboard()) return;
  for (auto& item : previous) Publish(item.first, std::move(item.second));
}

bool ModifiersReleased() {
  for (int key : {VK_SHIFT, VK_CONTROL, VK_MENU, VK_LWIN, VK_RWIN}) {
    if (GetAsyncKeyState(key) & 0x8000) return false;
  }
  return true;
}

InsertResult SendPaste() {
  INPUT batch[4] = {};
  for (auto& entry : batch) entry.type = INPUT_KEYBOARD;
  batch[0].ki.wVk = batch[3].ki.wVk = VK_CONTROL;
  batch[1].ki.wVk = batch[2].ki.wVk = 'V';
  batch[2].ki.dwFlags = batch[3].ki.dwFlags = KEYEVENTF_KEYUP;
  const auto count = SendInput(4, batch, sizeof(INPUT));
  if (!count) return InsertResult::kNotSent;
  return count == 4 ? InsertResult::kInserted : InsertResult::kUncertain;
}
}  // namespace

bool CopyText(HWND owner, const std::wstring& text) {
  Clipboard guard(owner);
  return guard && !text.empty() && EmptyClipboard() && Write(text);
}

InsertResult PasteText(HWND owner, const std::wstring& text,
                       const std::function<bool()>& still_focused,
                       std::function<void()>& deferred_restore) {
  for (int i = 0; i < 50 && !ModifiersReleased(); ++i) Sleep(10);
  if (text.empty() || !ModifiersReleased() || !still_focused())
    return InsertResult::kNotSent;
  auto saved = std::make_shared<Selection>();
  auto& previous = *saved;
  {
    Clipboard clipboard(owner);
    if (!clipboard || !Snapshot(previous) || !still_focused() || !EmptyClipboard())
      return InsertResult::kNotSent;
    if (!PrivateText(text)) {
      Restore(previous);
      return InsertResult::kNotSent;
    }
  }
  // Closing can synthesize more text formats and change the sequence. A
  // concurrent explicit copy has the same owner but no temporary marker.
  const DWORD sequence = GetClipboardSequenceNumber();
  const auto sent = still_focused() && ModifiersReleased() &&
                            StillOurs(owner, sequence)
                        ? SendPaste()
                        : InsertResult::kNotSent;
  // Give the receiving process time to consume WM_PASTE. Never overwrite a
  // newer clipboard owner or retry an uncertain insertion.
  auto restore = [owner, sequence, saved, sent] {
    if (sent != InsertResult::kNotSent) Sleep(320);
    for (int attempt = 0; attempt < 12; ++attempt) {
      if (GetClipboardSequenceNumber() != sequence) break;
      Clipboard board(owner);
      if (board) {
        if (StillOurs(owner, sequence)) Restore(*saved);
        break;
      }
      Sleep(20);
    }
  };
  if (sent == InsertResult::kNotSent) {
    restore();
  } else {
    deferred_restore = std::move(restore);
  }
  return sent;
}
