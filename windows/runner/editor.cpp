#include "editor.h"

#include <memory>
#include <utility>

#include "editor_control.h"
#include "editor_target.h"

namespace {
constexpr UINT kComplete = WM_APP + 31;
constexpr UINT_PTR kCheck = 0x4160;
constexpr UINT_PTR kPreview = 0x4161;
thread_local Editor* watcher = nullptr;
thread_local Editor* observer = nullptr;
}  // namespace

Editor::Editor(HWND owner, Notify notify, Locate locate)
    : owner_(owner), paste_(owner), notify_(std::move(notify)),
      locate_(std::move(locate)) {}

Editor::~Editor() {
  StopObserving();
  StopWatching();
  ++epoch_;
  paste_.Stop();
  {
    std::lock_guard<std::mutex> guard(mutex_);
    closing_ = true;
    jobs_.clear();
  }
  signal_.notify_one();
  if (worker_.joinable()) worker_.join();
}

void Editor::Enqueue(Task task, Reply reply) {
  if (!worker_.joinable()) worker_ = std::thread(&Editor::Run, this);
  {
    std::lock_guard<std::mutex> guard(mutex_);
    jobs_.push_back({std::move(task), std::move(reply)});
  }
  signal_.notify_one();
}

void Editor::EnqueueField(Task task, Reply reply) {
  // Read geometry on the automation worker. Only the monitor handle crosses
  // back to the window thread, subject to the same revocation as the target.
  const auto token = epoch_.load();
  auto monitor = std::make_shared<HMONITOR>(nullptr);
  Enqueue(
      [task = std::move(task), monitor](EditorTarget& target) {
        if (!task(target)) return false;
        if (GetSystemMetrics(SM_CMONITORS) > 1)
          *monitor = target.FieldMonitor();
        return true;
      },
      [this, token, monitor, reply = std::move(reply)](bool ok) {
        if (ok && token == epoch_ && watched_ == FocusedControl())
          locate_(*monitor);
        reply(ok);
      });
}

void Editor::Run() {
  const HRESULT initialized = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
  // All automation objects must be released before this apartment closes.
  ProcessJobs(SUCCEEDED(initialized));
  if (SUCCEEDED(initialized)) CoUninitialize();
}

void Editor::ProcessJobs(bool available) {
  EditorTarget target;
  for (;;) {
    Job job;
    {
      std::unique_lock<std::mutex> lock(mutex_);
      signal_.wait(lock, [this] { return closing_ || !jobs_.empty(); });
      if (closing_) return;
      job = std::move(jobs_.front());
      jobs_.pop_front();
    }
    const bool ok = available && job.task(target);
    if (job.reply) {
      {
        std::lock_guard<std::mutex> lock(mutex_);
        results_.push_back([ok, reply = std::move(job.reply)] { reply(ok); });
      }
      PostMessageW(owner_, kComplete, 0, 0);
    }
    // Acknowledge dispatch immediately. Keep restoration on the same worker
    // so the next paste and shutdown cannot overtake the saved clipboard.
    paste_.Finish();
  }
}

void Editor::Complete() {
  std::deque<std::function<void()>> results;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    results.swap(results_);
  }
  for (const auto& reply : results) reply();
}

void CALLBACK Editor::Changed(HWINEVENTHOOK hook, DWORD, HWND window,
                              LONG object, LONG, DWORD, DWORD) {
  // WINEVENT_OUTOFCONTEXT delivers callbacks on this window's message loop.
  if (observer && hook == observer->move_end_) {
    // Moving the window changes placement without revoking its active field.
    if (observer->following_ && window == GetForegroundWindow())
      SetTimer(observer->owner_, kPreview, 100, nullptr);
    return;
  }
  if (observer && (hook == observer->idle_focus_ ||
                   hook == observer->idle_window_)) {
    observer->FocusChanged();
    return;
  }
  if (!watcher) return;
  if (hook == watcher->focus_hook_ && watcher->pending_ == Pending::kStart &&
      watcher->RendererFocus(window, object))
    return;
  const bool destroyed = hook == watcher->destroy_hook_ &&
                         window == watcher->watched_ && object == OBJID_WINDOW;
  if (destroyed) {
    // A replacement control may immediately reuse this window handle.
    watcher->watched_ = nullptr;
    ++watcher->epoch_;
  }
  if (hook == watcher->focus_hook_ || hook == watcher->window_hook_ ||
      destroyed) {
    watcher->Lost();
  }
}

bool Editor::RendererFocus(HWND window, LONG object) const {
  // Enabling browser accessibility can announce a focused child of the
  // same host. Only tolerate this during initial discovery. Activation
  // validates the resulting element and caret before recording starts.
  return object == OBJID_CLIENT && watched_ == FocusedControl() &&
         editor_control::BrowserHost(watched_) &&
         (window == watched_ || IsChild(watched_, window));
}

void Editor::StopObserving() {
  ++revision_;
  KillTimer(owner_, kPreview);
  if (idle_focus_) UnhookWinEvent(idle_focus_);
  if (idle_window_) UnhookWinEvent(idle_window_);
  if (move_end_) UnhookWinEvent(move_end_);
  idle_focus_ = idle_window_ = move_end_ = nullptr;
  observer = nullptr;
}

void Editor::Observe(bool automatic, bool visible) {
  const bool enable = automatic && !automatic_;
  automatic_ = automatic;
  visible_ = visible;
  following_ = visible;
  if (!automatic && !visible) return StopObserving();
  if (!idle_focus_) {
    observer = this;
    idle_focus_ = SetWinEventHook(EVENT_OBJECT_FOCUS, EVENT_OBJECT_FOCUS,
                                  nullptr, Changed, 0, 0, WINEVENT_OUTOFCONTEXT);
    idle_window_ = SetWinEventHook(EVENT_SYSTEM_FOREGROUND,
                                   EVENT_SYSTEM_FOREGROUND, nullptr, Changed,
                                   0, 0, WINEVENT_OUTOFCONTEXT);
    move_end_ = SetWinEventHook(EVENT_SYSTEM_MOVESIZEEND,
                                EVENT_SYSTEM_MOVESIZEEND, nullptr, Changed,
                                0, 0, WINEVENT_OUTOFCONTEXT);
    if (!idle_focus_ || !idle_window_) {
      StopObserving();
      if (visible_) notify_("fieldLeft", "");
      return;
    }
  }
  if (enable && !visible_) FocusChanged();
}

void Editor::FocusChanged() {
  ++revision_;
  locate_(nullptr);
  if (visible_) {
    visible_ = false;
    notify_("fieldLeft", "");
  }
  if (automatic_ || following_) SetTimer(owner_, kPreview, 100, nullptr);
}

void Editor::TogglePill() {
  if (visible_) {
    notify_("show", "");
    return;
  }
  Probe(true);
}

// Inspect the focused control on the existing automation worker. A passive
// preview must never capture, release or change the current dictation target.
void Editor::Probe(bool requested) {
  if (pending_ != Pending::kNone || !id_.empty() || probing_) return;
  HWND focus = FocusedControl();
  if (!focus) {
    if (requested) notify_("noField", "");
    return;
  }
  probing_ = true;
  auto monitor = std::make_shared<HMONITOR>(nullptr);
  Enqueue(
      [this, focus, monitor, token = epoch_.load()](EditorTarget&) {
        EditorTarget candidate;
        if (!candidate.Discover(focus, [this, token] { return token == epoch_; }))
          return false;
        if (GetSystemMetrics(SM_CMONITORS) > 1)
          *monitor = candidate.FieldMonitor();
        return true;
      },
      [this, requested, focus, monitor, revision = revision_](bool ok) {
        probing_ = false;
        if (revision != revision_) {
          if (automatic_ || following_) SetTimer(owner_, kPreview, 100, nullptr);
          return;
        }
        if (pending_ != Pending::kNone || !id_.empty() || FocusedControl() != focus)
          return;
        if (ok) locate_(*monitor);
        if (requested)
          notify_(ok ? "show" : "noField", "");
        else if (ok && automatic_ && !visible_)
          notify_("fieldEntered", "");
      });
}

bool Editor::Watch(HWND focus) {
  DWORD process = 0;
  if (!GetWindowThreadProcessId(focus, &process) || !process) return false;
  watcher = this;
  watched_ = focus;
  destroy_hook_ =
      SetWinEventHook(EVENT_OBJECT_DESTROY, EVENT_OBJECT_DESTROY, nullptr,
                      Changed, process, 0, WINEVENT_OUTOFCONTEXT);
  focus_hook_ = SetWinEventHook(EVENT_OBJECT_FOCUS, EVENT_OBJECT_FOCUS, nullptr,
                                Changed, process, 0, WINEVENT_OUTOFCONTEXT);
  window_hook_ =
      SetWinEventHook(EVENT_SYSTEM_FOREGROUND, EVENT_SYSTEM_FOREGROUND, nullptr,
                      Changed, 0, 0, WINEVENT_OUTOFCONTEXT);
  if (focus_hook_ && window_hook_ && destroy_hook_ &&
      SetTimer(owner_, kCheck, 350, nullptr))
    return true;
  StopWatching();
  return false;
}

void Editor::StopWatching(bool keep_origin) {
  if (focus_hook_) UnhookWinEvent(focus_hook_);
  if (window_hook_) UnhookWinEvent(window_hook_);
  focus_hook_ = window_hook_ = nullptr;
  KillTimer(owner_, kCheck);
  if (keep_origin) return;
  watcher = nullptr;
  watched_ = nullptr;
  if (destroy_hook_) UnhookWinEvent(destroy_hook_);
  destroy_hook_ = nullptr;
}

void Editor::Press(const std::string& action, bool clipboard) {
  if (pending_ != Pending::kNone) return;
  if (!id_.empty() || !original_.empty()) {
    notify_("finish", "");
    return;
  }
  locate_(nullptr);
  HWND focus = FocusedControl();
  if (!focus || !Watch(focus)) {
    notify_(action, "");
    return;
  }
  const unsigned token = ++epoch_;
  pending_ = Pending::kStart;
  release_ = -1;
  auto outcome = std::make_shared<std::string>(action);
  EnqueueField(
      [this, focus, token, clipboard, outcome](EditorTarget& target) {
        if (token != epoch_) return false;
        if (!target.Discover(focus, [this, token] { return token == epoch_; })) {
          if (*outcome == "press" && target.NoField()) return false;
          *outcome = target.UnsupportedSelection() ? "unsupportedSelection" : "noField";
          return false;
        }
        if (!clipboard && target.NeedsPaste()) {
          *outcome = "pasteDisabled";
          target.Reset();
          return false;
        }
        return true;
      },
      [this, outcome, token](bool ok) { OnCapture(*outcome, token, ok); });
}

void Editor::OnCapture(const std::string& action, unsigned token, bool ok) {
  if (token != epoch_) return;
  pending_ = Pending::kNone;
  if (ok) {
    id_ = std::to_string(token);
    original_ = id_;
  } else {
    StopWatching();
  }
  notify_(action, id_);
  if (release_ >= 0) Release(release_);
}

void Editor::Release(int millis) {
  if (pending_ != Pending::kNone) {
    release_ = millis;
    return;
  }
  release_ = -1;
  notify_("release", std::to_string(millis));
}

void Editor::Lost() {
  const bool starting = pending_ == Pending::kStart;
  if (!id_.empty() || pending_ != Pending::kNone)
    Unbind(!committed_ && !id_.empty() && id_ == original_);
  if (starting) notify_("noField", "");
}

void Editor::Validate(std::string id, Reply reply) {
  if (id.empty() || id != id_ || committed_) {
    reply(false);
    return;
  }
  const auto token = epoch_.load();
  EnqueueField(
      [this, token](EditorTarget& target) {
        return token == epoch_ && target.Matches() && token == epoch_;
      },
      [this, token, reply = std::move(reply)](bool ok) {
        reply(ok && token == epoch_);
      });
}

void Editor::Commit(const std::string& id, std::wstring text, bool clipboard,
                    Inserted reply) {
  if (id.empty() || id != id_ || committed_) {
    reply(committed_ && id == id_ ? InsertResult::kUncertain
                                  : InsertResult::kNotSent);
    return;
  }
  committed_ = true;
  const auto token = epoch_.load();
  auto result = std::make_shared<InsertResult>(InsertResult::kNotSent);
  Enqueue(
      [this, token, clipboard, text = std::move(text), result,
       automatic = id == original_](EditorTarget& target) {
        if (automatic && target.RequiresGesture()) return false;
        *result = target.Insert(paste_, text, clipboard,
                                [this, token] { return token == epoch_; });
        return true;
      },
      [result, reply = std::move(reply)](bool) { reply(*result); });
}

void Editor::End(const std::string& id) {
  if (id.empty() || (id != id_ && id != original_)) return;
  Unbind(false);
}

void Editor::Unbind(bool keep_origin) {
  ++epoch_;
  StopWatching(keep_origin);
  id_.clear();
  pending_ = Pending::kNone;
  checking_ = committed_ = false;
  release_ = -1;
  if (keep_origin) return;
  original_.clear();
  Enqueue(
      [](EditorTarget& target) {
        target.Reset();
        return true;
      },
      {});
}

bool Editor::Message(UINT message, WPARAM wparam) {
  if (paste_.Message(message, wparam)) return true;
  if (message == kComplete) {
    Complete();
    return true;
  }
  if (message == WM_TIMER && wparam == kPreview) {
    KillTimer(owner_, kPreview);
    if ((automatic_ && !visible_) || following_) Probe(false);
    return true;
  }
  if (message != WM_TIMER || wparam != kCheck) return false;
  if (!id_.empty() && !checking_ && !committed_) {
    checking_ = true;
    Validate(id_, [this, token = epoch_.load()](bool ok) {
      if (token != epoch_) return;
      checking_ = false;
      if (!ok && !committed_) Lost();
    });
  }
  return true;
}
