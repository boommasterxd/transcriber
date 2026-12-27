#pragma once

#include <flutter_linux/flutter_linux.h>

#include <functional>
#include <memory>
#include <string>

#include "portal_clipboard.h"
#include "portal_keyboard.h"

namespace paste {
// A remembered grant is dormant. Only a verified paste opens a new session.
class WaylandPaste : public std::enable_shared_from_this<WaylandPaste> {
 public:
  using Lost = std::function<void()>;
  using Renew = std::function<void(const std::string&)>;
  WaylandPaste(Lost lost, Renew renew, Clipboard::Prompt prompt);
  void Remember(const std::string& token);
  void Forget();
  bool Ready() const { return Active() || !token_.empty(); }
  ~WaylandPaste();
  void Request(GtkWindow* parent, FlMethodCall* call);
  void Close();
  void CancelPending();
  bool Asking() const { return clipboard_ && clipboard_->Asking(); }
  void Decide(bool replace);
  void Extend();
  bool Active() const { return clipboard_ && !Opening(); }
  // Only a remembered grant can open a fresh session after this handoff.
  bool Retiring() const { return idle_ && Active() && !token_.empty(); }
  const char* Unavailable() const;
  void Inspect(GtkWindow* parent);
  void Paste(const char* text, gint64 since, Clipboard::Check check, Clipboard::Reply reply);

 private:
  enum class Step { kCreate, kDevices, kClipboard, kStart };
  bool Opening() const { return request_ || pending_; }
  void Open();
  void KeyboardReady();
  void Deliver();
  void Retire();
  void Subscribe();
  void Timeout(guint seconds);
  void Settle(bool allowed);
  void StopObject(const char* type, std::string& path);
  void Signal(const char* object, const char* type, GVariant* args);
  void Ask(Step step);
  void StartWithParent();
  void Response(GVariant* options);
  void Confirm(GVariant* options);
  void Failed();

  Lost lost_;
  Renew renew_;
  Clipboard::Prompt prompt_;
  std::shared_ptr<WaylandCopy> copy_;
  std::string token_;
  std::function<void(bool)> pending_;
  guint idle_ = 0;
  GDBusConnection* bus_ = nullptr;
  GtkWindow* parent_ = nullptr;
  GdkWindow* exported_ = nullptr;
  std::string handle_;
  FlMethodCall* request_ = nullptr;
  std::shared_ptr<Clipboard> clipboard_;
  std::shared_ptr<Keyboard> keyboard_;
  guint timer_ = 0;
  guint response_ = 0;
  guint closed_ = 0;
  guint clips_ = 0;
  guint watch_ = 0;
  guint64 serial_ = 0;
  std::string session_;
  std::string path_;
  Step step_ = Step::kCreate;
};
}  // namespace paste
