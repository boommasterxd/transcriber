#pragma once

#include <atspi/atspi.h>

#include <functional>
#include <optional>
#include <string>
#include <utility>

#include "editor_field.h"
#include "field_point.h"
#include "insert_result.h"

class Editor {
 public:
  using Invalidated = std::function<void(const std::string&)>;
  using Presence = std::function<void(bool)>;
  using Located = std::function<void(std::optional<FieldPoint>)>;
  explicit Editor(Invalidated invalidated, Presence presence = {});
  ~Editor();
  void Listen(bool enabled);
  void Observe(bool automatic, bool visible);
  void OnLocation(Located locate) { locate_ = std::move(locate); }
  void OnNoticeInteraction(std::function<void()> dismiss) {
    dismiss_notice_ = std::move(dismiss);
  }
  bool CanStart();
  std::string Begin();
  // Empty original means an explicit confirmation, always at current focus.
  std::string Prepare(const std::string& original);
  // Only after a failed Begin/CanStart that asked Chromium for its controls.
  bool WaitForFocus(std::function<void()> retry);
  bool Waiting() const { return wait_ != 0; }
  void CancelWait();
  bool Validate(const std::string& id);
  std::function<bool()> PasteCheck(const std::string& id, bool reconnect);
  bool NeedsPaste() const { return needs_paste_; }
  bool NeedsKeyRelease(const std::string& id) const;
  bool ModifiersHeld() const;
  bool Active() const { return target_ != nullptr; }
  bool UnsupportedSelection() const { return unsupported_selection_; }
  bool BlockedField() const { return blocked_field_; }
  bool MissingAccessibility() const;
  void Revoke() { Lost(); }
  InsertResult Commit(const std::string& id, const char* text, bool clipboard);
  void End(const std::string& id);
  static bool Copy(const char* text);

 private:
  static void Event(AtspiEvent* event, gpointer data);
  void Focus(AtspiAccessible* object);
  void Activated(AtspiAccessible* object);
  void Deactivated(AtspiAccessible* object);
  void FieldSignal(AtspiAccessible* object, bool leaving);
  void PositionChanged(AtspiAccessible* object);
  void CaretMoved(AtspiAccessible* object);
  void DiscoverFromCaret(AtspiAccessible* object);
  AtspiAccessible* Resolve();
  AtspiAccessible* CommitFocus(AtspiAccessible* current, AtspiAccessible* object);
  std::string RecheckOrigin(const std::string& original);
  std::string Bind(AtspiAccessible* object);
  InsertResult PasteX11(const std::string& id, const char* text);
  void ForgetOrigin();
  void Schedule(bool discover = false);
  void Check();
  void Locate(AtspiAccessible* object);
  void Lost();
  void Clear();

  Invalidated invalidated_;
  Presence presence_;
  Located locate_;
  std::function<void()> dismiss_notice_;
  guint check_ = 0;
  guint wait_ = 0;
  std::function<void()> retry_;
  bool loading_ = false;
  bool automatic_ = false;
  bool watching_ = false;
  bool verified_ = false;
  bool visible_ = false;
  bool missed_check_ = false;
  bool dismissed_ = false;
  bool unsupported_selection_ = false;
  bool blocked_field_ = false;
  AtspiEventListener* listener_ = nullptr;
  AtspiAccessible* focused_ = nullptr;
  AtspiAccessible* window_ = nullptr;
  AtspiAccessible* target_ = nullptr;
  AtspiAccessible* origin_ = nullptr;
  AtspiAccessible* origin_window_ = nullptr;
  std::string origin_id_;
  field::Position origin_position_;
  unsigned long focus_epoch_ = 0;
  std::string session_;
  unsigned long serial_ = 0;
  field::Position position_;
  bool needs_paste_ = false;
  bool opening_keyboard_ = false;
  guint reactivation_ = 0;
  unsigned long x11_focus_ = 0;
};
