#pragma once

#include <windows.h>

#include <atomic>
#include <condition_variable>
#include <deque>
#include <functional>
#include <mutex>
#include <string>
#include <thread>

#include "clipboard.h"
#include "insert_result.h"

class EditorTarget;

// Marshal all automation calls to one MTA, and channel replies back to the
// platform thread. The epoch is revoked immediately on the window thread.
class Editor {
 public:
  using Reply = std::function<void(bool)>;
  using Prepared = std::function<void(const std::string&)>;
  using Inserted = std::function<void(InsertResult)>;
  using Notify = std::function<void(const std::string&, const std::string&)>;
  using Locate = std::function<void(HMONITOR)>;
  Editor(HWND owner, Notify notify, Locate locate);
  ~Editor();

  void Press(const std::string& action, bool clipboard);
  void Observe(bool automatic, bool visible);
  void TogglePill();
  void Release(int millis);
  void Validate(std::string id, Reply reply);
  void Prepare(const std::string& original, Prepared reply);
  void Commit(const std::string& id, std::wstring text, bool clipboard,
              Inserted reply);
  void End(const std::string& id);
  bool Message(UINT message, WPARAM wparam);

 private:
  using Task = std::function<bool(EditorTarget&)>;
  struct Job {
    Task task;
    Reply reply;
  };
  void Enqueue(Task task, Reply reply);
  void EnqueueField(Task task, Reply reply);
  void Run();
  void ProcessJobs(bool available);
  void Complete();
  void Lost();
  bool RendererFocus(HWND window, LONG object) const;
  void StopWatching(bool keep_origin = false);
  void Unbind(bool keep_origin);
  void BindDestination(HWND focus, bool restored, Prepared reply);
  void OnCapture(const std::string& action, unsigned token, bool ok);
  bool Watch(HWND focus);
  void FocusChanged();
  void Probe(bool requested);
  void StopObserving();
  static void CALLBACK Changed(HWINEVENTHOOK hook, DWORD event, HWND window,
                               LONG object, LONG child, DWORD thread,
                               DWORD time);

  HWND owner_;
  ClipboardPaste paste_;
  Notify notify_;
  Locate locate_;
  std::atomic_uint epoch_{0};
  std::string id_;
  std::string original_;
  HWINEVENTHOOK focus_hook_ = nullptr;
  HWINEVENTHOOK window_hook_ = nullptr;
  HWINEVENTHOOK destroy_hook_ = nullptr;
  HWND watched_ = nullptr;
  enum class Pending { kNone, kStart, kDestination };
  Pending pending_ = Pending::kNone;
  bool checking_ = false;
  bool committed_ = false;
  int release_ = -1;
  HWINEVENTHOOK idle_focus_ = nullptr;
  HWINEVENTHOOK idle_window_ = nullptr;
  HWINEVENTHOOK move_end_ = nullptr;
  bool automatic_ = false;
  bool visible_ = false;
  bool following_ = false;
  bool probing_ = false;
  unsigned revision_ = 0;

  std::mutex mutex_;
  std::condition_variable signal_;
  std::deque<Job> jobs_;
  std::deque<std::function<void()>> results_;
  bool closing_ = false;
  std::thread worker_;
};
