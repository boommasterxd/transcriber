#pragma once

#include <gtk/gtk.h>

#include <memory>

#include "insert_result.h"
#include "portal_keyboard.h"
#include "portal_pipe.h"

namespace paste {
class WaylandSelection;
class WaylandCopy;

// The portal owns the temporary dictation. KWin needs a separate owner
// for the restored copy because it clears portal offers at session close.
class Clipboard : public std::enable_shared_from_this<Clipboard> {
 public:
  using Check = std::function<bool()>;
  using Reply = std::function<void(InsertResult)>;
  // Zero seconds closes the replacement prompt.
  using Prompt = std::function<bool(int seconds, bool can_extend)>;
  Clipboard(GDBusConnection* bus, std::string session,
            std::weak_ptr<Keyboard> keyboard, std::shared_ptr<WaylandCopy> copy,
            Prompt prompt);
  ~Clipboard();
  void Inspect(GtkWindow* parent);
  void Discover(std::function<void()> ready);
  bool Busy() const {
    return reply_ || timer_ || writers_ || restoring_ ||
           (owned_ && g_get_monotonic_time() < handoff_until_);
  }
  const char* Unavailable() const;
  void Changed(GVariant* options);
  void Transfer(const char* type, guint serial);
  void Paste(const char* text, gint64 since, Check check, Reply reply);
  void Revoke();
  bool Asking() const { return asking_; }
  void Decide(bool replace);
  void Extend();

 private:
  void TargetsFound(GdkAtom* targets, int count);
  void Formats(const char* const* types, gsize count);
  void Prepare(size_t index = 0);
  void InspectKde();
  void Ask();
  bool UpdateQuestion();
  void Dismiss();
  void VerifyOffer();
  void LostSelection();
  void RestoreKde();
  void Offer();
  void Publish();
  void Deliver();
  void Finish(bool delivered);
  void Arm(guint milliseconds);
  void CancelTimer();
  void Restore();

  GDBusConnection* bus_;
  std::weak_ptr<Keyboard> keyboard_;
  std::string session_;
  std::optional<Targets> formats_;
  std::shared_ptr<WaylandCopy> copy_;
  Prompt prompt_;
  const char* problem_ = nullptr;
  std::unique_ptr<WaylandSelection> snapshot_;
  bool asking_ = false;
  bool restoring_ = false;
  bool inspected_ = false;
  bool owned_ = false;
  bool sending_ = false;
  guint timer_ = 0;
  gint64 question_deadline_ = 0;
  int extensions_ = 0;
  gint64 handoff_until_ = 0;
  guint writers_ = 0;
  guint64 generation_ = 0;
  Selection served_;
  Selection previous_;
  std::string pending_;
  Check check_;
  Reply reply_;
};
}  // namespace paste
