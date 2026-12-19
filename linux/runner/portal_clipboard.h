#pragma once

#include <gtk/gtk.h>

#include <memory>

#include "insert_result.h"
#include "portal_keyboard.h"
#include "portal_pipe.h"

namespace paste {
// The portal owns the offer. Keep saved data only until a different
// owner takes over or the user ends the permission session.
class Clipboard : public std::enable_shared_from_this<Clipboard> {
 public:
  using Check = std::function<bool()>;
  using Reply = std::function<void(InsertResult)>;
  Clipboard(GDBusConnection* bus, std::string session,
            std::weak_ptr<Keyboard> keyboard);
  ~Clipboard();
  void Inspect(GtkWindow* parent);
  void Discover(std::function<void()> ready);
  bool Busy() const {
    return reply_ || timer_ || (g_get_monotonic_time() < handoff_until_ &&
                                (owned_ || writers_));
  }
  const char* Unavailable() const;
  void Changed(GVariant* options);
  void Transfer(const char* type, guint serial);
  void Paste(const char* text, gint64 since, Check check, Reply reply);

 private:
  void TargetsFound(GdkAtom* targets, int count);
  void Formats(const char* const* types, gsize count);
  void Prepare(size_t index = 0);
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
  bool inspected_ = false;
  bool owned_ = false;
  bool sending_ = false;
  guint timer_ = 0;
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
