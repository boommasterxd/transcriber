#include "clipboard.h"

#include <ole2.h>

#include <chrono>
#include <cstring>
#include <memory>
#include <type_traits>
#include <utility>
#include <vector>

#include "browser_paste.h"
#include "clipboard_formats.h"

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
using Blocks = std::vector<std::pair<UINT, Block>>;
struct Selection {
  Blocks sources;
  Blocks content;
};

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

// Read just the documented DWORD policy, never the protected text.
bool Excluded(UINT format) {
  const auto handle = static_cast<HGLOBAL>(GetClipboardData(format));
  if (!handle || GlobalSize(handle) < sizeof(DWORD)) return false;
  const auto* flag = static_cast<const DWORD*>(GlobalLock(handle));
  if (!flag) return false;
  const bool excluded = *flag == 0;
  GlobalUnlock(handle);
  return excluded;
}

std::optional<paste::ClipboardPlan> Formats() {
  paste::ClipboardFormats offered;
  UINT format = 0;
  for (;;) {
    SetLastError(ERROR_SUCCESS);
    format = EnumClipboardFormats(format);
    if (!format) break;
    if (!offered.Include(format)) return std::nullopt;
  }
  if (GetLastError() != ERROR_SUCCESS) return std::nullopt;
  return offered.Plan(Excluded);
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
  const auto wanted = Formats();
  if (!wanted) return false;
  SIZE_T remaining = 64 * 1024 * 1024;
  for (const auto& [format, storage] : *wanted) {
    HGLOBAL handle = static_cast<HGLOBAL>(GetClipboardData(format));
    if (!handle) return false;
    auto size = GlobalSize(handle);
    if (!size || size > remaining) return false;
    if (storage == paste::Storage::kOrigin) {
      // Let Windows duplicate the opaque origin. Never parse the URL or
      // identifiers. A partial snapshot must leave the original intact.
      Block source(static_cast<HGLOBAL>(OleDuplicateData(
          handle, static_cast<CLIPFORMAT>(format), GMEM_MOVEABLE)));
      if (!source || GlobalSize(source.get()) != size) return false;
      previous.sources.emplace_back(format, std::move(source));
      remaining -= size;
      continue;
    }
    const void* data = GlobalLock(handle);
    if (!data) return false;
    if (format == CF_UNICODETEXT) size = TextBytes(data, size);
    auto block = size ? Duplicate(data, size) : Block{};
    GlobalUnlock(handle);
    if (!block) return false;
    previous.content.emplace_back(format, std::move(block));
    remaining -= size;
  }
  return true;
}

bool StillOurs(HWND owner, DWORD sequence) {
  return GetClipboardOwner() == owner &&
         IsClipboardFormatAvailable(paste::Privacy().exclude) &&
         GetClipboardSequenceNumber() == sequence;
}

bool OfferText() {
  const auto& hints = paste::Privacy();
  const DWORD no = 0;
  if (!hints.exclude || !hints.history || !hints.cloud ||
      !Set(hints.exclude, &no, sizeof(no)) ||
      !Set(hints.history, &no, sizeof(no)) ||
      !Set(hints.cloud, &no, sizeof(no)))
    return false;
  // A null handle advertises delayed rendering and also returns null on
  // success. Verify the advertised format before dispatching Ctrl+V.
  SetClipboardData(CF_UNICODETEXT, nullptr);
  return IsClipboardFormatAvailable(CF_UNICODETEXT) != FALSE;
}

void Replace(Selection& previous) {
  if (!EmptyClipboard()) return;
  // Never publish the saved content without its original transfer metadata.
  for (auto& item : previous.sources) {
    if (!Publish(item.first, std::move(item.second))) {
      EmptyClipboard();
      return;
    }
  }
  for (auto& item : previous.content) Publish(item.first, std::move(item.second));
}

void RestoreContents(HWND owner, DWORD sequence, Selection& previous,
                     bool shutdown) {
  // EmptyClipboard can synchronously notify the owner. Never hold the
  // mutex across it. A newer copy, including one by this app, always wins.
  for (int attempt = 0; attempt < 12; ++attempt) {
    if (!StillOurs(owner, sequence)) return;
    Clipboard board(owner);
    if (board) {
      if (StillOurs(owner, sequence)) Replace(previous);
      return;
    }
    if (shutdown) return;
    Sleep(20);
  }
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

struct ClipboardPaste::Offer {
  Block text;
  Selection previous;
  std::unique_ptr<paste::BrowserPaste> browser;
  DWORD sequence = 0;
  DWORD target = 0;
  bool target_read = false;
  bool lost = false;
  bool close_requested = false;
};

ClipboardPaste::ClipboardPaste(HWND owner) : owner_(owner) {}
ClipboardPaste::~ClipboardPaste() {
  // The worker has joined. EmptyClipboard can now notify this window
  // directly instead of waiting for a window thread blocked in join().
  Restore(true);
}

bool ClipboardPaste::Message(UINT message, WPARAM format) {
  if (message != WM_DESTROYCLIPBOARD && message != WM_RENDERFORMAT &&
      message != WM_RENDERALLFORMATS && message != WM_CLOSE)
    return false;
  std::lock_guard<std::mutex> guard(mutex_);
  if (!offer_) return false;
  // Keep the owner pumping messages while an already queued Ctrl+V can
  // still request the dictation. Resume normal close after restoration.
  if (message == WM_CLOSE) {
    offer_->close_requested = true;
    return true;
  }
  // Never persist an unrequested dictation when the owner window closes.
  if (message == WM_RENDERALLFORMATS) return true;
  if (message == WM_DESTROYCLIPBOARD) {
    offer_->lost = true;
    if (offer_->browser) offer_->browser->signal()->Cancel();
  } else {
    if (format != CF_UNICODETEXT || stopping_ || offer_->lost || !offer_->text ||
        !StillOurs(owner_, offer_->sequence))
      return false;
    // The requester already holds the clipboard open. It can be a clipboard
    // manager, so a first read alone does not prove that the target pasted.
    DWORD reader = 0;
    GetWindowThreadProcessId(GetOpenClipboardWindow(), &reader);
    if (!SetClipboardData(CF_UNICODETEXT, offer_->text.get())) return false;
    offer_->text.release();
    offer_->sequence = GetClipboardSequenceNumber();
    offer_->target_read = reader && reader == offer_->target;
    if (offer_->browser) offer_->browser->signal()->Rendered();
  }
  changed_.notify_one();
  return true;
}

void ClipboardPaste::Stop() {
  std::lock_guard<std::mutex> guard(mutex_);
  stopping_ = true;
  if (offer_ && offer_->browser) offer_->browser->signal()->Cancel();
  changed_.notify_one();
}

bool ClipboardPaste::Ready() {
  std::lock_guard<std::mutex> guard(mutex_);
  return !stopping_ && !offer_->lost && StillOurs(owner_, offer_->sequence);
}

InsertResult ClipboardPaste::Send(
    const std::wstring& text, const std::function<bool()>& still_focused,
    IUIAutomation* client, IUIAutomationElement* browser_field) {
  for (int i = 0; i < 50 && !ModifiersReleased(); ++i) Sleep(10);
  if (text.empty() || !ModifiersReleased() || !still_focused())
    return InsertResult::kNotSent;
  auto next = std::make_unique<Offer>();
  next->text = Duplicate(text.c_str(), (text.size() + 1) * sizeof(wchar_t));
  if (!next->text) return InsertResult::kNotSent;
  if (browser_field)
    next->browser = std::make_unique<paste::BrowserPaste>(client, browser_field);
  GetWindowThreadProcessId(GetForegroundWindow(), &next->target);
  {
    Clipboard clipboard(owner_);
    if (!clipboard || !Snapshot(next->previous) || !still_focused() ||
        !EmptyClipboard())
      return InsertResult::kNotSent;
    if (!OfferText()) {
      Replace(next->previous);
      return InsertResult::kNotSent;
    }
  }
  // Closing can synthesize formats and change the sequence number.
  {
    std::lock_guard<std::mutex> guard(mutex_);
    next->sequence = GetClipboardSequenceNumber();
    offer_ = std::move(next);
  }
  const auto sent = still_focused() && ModifiersReleased() && Ready()
                        ? SendPaste()
                        : InsertResult::kNotSent;
  if (sent == InsertResult::kNotSent) Restore();
  return sent;
}

void ClipboardPaste::Finish() {
  using namespace std::chrono_literals;
  std::unique_lock<std::mutex> guard(mutex_);
  if (!offer_) return;
  // SendInput only queues the shortcut. A browser can prefetch long
  // before the edit. The request and edit share one bounded wait.
  const auto interrupted = [this] { return stopping_ || offer_->lost; };
  const auto start = std::chrono::steady_clock::now();
  const auto deadline = start + 1500ms;
  changed_.wait_until(guard, deadline, [&] { return interrupted() || !offer_->text; });
  if (!interrupted() && !offer_->text) {
    if (offer_->browser) {
      auto* edit = offer_->browser->signal();
      guard.unlock();
      edit->WaitUntil(deadline);
      guard.lock();
    } else if (!offer_->target_read) {
      changed_.wait_until(guard, start + 700ms, interrupted);
    }
    changed_.wait_for(guard, 150ms, interrupted);
  }
  auto browser = std::move(offer_->browser);
  guard.unlock();
  Restore();
  // Unsubscribe on this worker, even if shutdown deferred restoration.
  browser.reset();
}

void ClipboardPaste::Restore(bool shutdown) {
  {
    std::lock_guard<std::mutex> guard(mutex_);
    if (!offer_ || (stopping_ && !shutdown)) return;
    // Stop rendering but keep deferring WM_CLOSE through EmptyClipboard.
    offer_->lost = true;
  }
  RestoreContents(owner_, offer_->sequence, offer_->previous, shutdown);
  std::unique_ptr<Offer> finished;
  {
    std::lock_guard<std::mutex> guard(mutex_);
    finished = std::move(offer_);
  }
  if (finished->close_requested && !shutdown)
    PostMessageW(owner_, WM_CLOSE, 0, 0);
}
