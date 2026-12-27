#include "editor.h"

#include <utility>

#include "editor_target.h"

// Called only for an explicit stop or confirmation. A timeout uses the
// original, revocable ID directly. Never activate a background window.
void Editor::Prepare(const std::string& original, Prepared reply) {
  HWND focus = FocusedControl();
  if (!focus || original != original_ || pending_ != Pending::kNone || committed_ ||
      (!id_.empty() && id_ != original)) {
    reply("");
    return;
  }
  HWND origin = watched_;
  if (!origin || origin == focus ||
      GetAncestor(origin, GA_ROOT) != GetForegroundWindow())
    return BindDestination(focus, false, std::move(reply));

  // Keep the destroy hook throughout the asynchronous UIA request. Only
  // the expected return to the exact original HWND may change focus.
  Unbind(true);
  const unsigned token = epoch_.load();
  Enqueue(
      [this, token, focus](EditorTarget& target) {
        return target.ReturnFocus(focus, [this, token] { return token == epoch_; });
      },
      [this, token, focus, origin, revision = revision_,
       reply = std::move(reply)](bool restored) mutable {
        const auto expected = restored ? origin : focus;
        if (token != epoch_ || (!restored && revision != revision_) ||
            FocusedControl() != expected) {
          reply("");
          return;
        }
        BindDestination(expected, restored, std::move(reply));
      });
}

void Editor::BindDestination(HWND focus, bool restored, Prepared reply) {
  Unbind(true);
  StopWatching();
  if (!Watch(focus) || FocusedControl() != focus) {
    Unbind(false);
    reply("");
    return;
  }
  pending_ = Pending::kDestination;
  const unsigned token = ++epoch_;
  EnqueueField(
      [this, focus, restored, token](EditorTarget& target) {
        return token == epoch_ &&
               (restored ? target.Matches() : target.Capture(focus));
      },
      [this, token, reply = std::move(reply)](bool ok) {
        if (token != epoch_ || !ok) {
          if (token == epoch_) Unbind(false);
          reply("");
          return;
        }
        pending_ = Pending::kNone;
        original_.clear();
        id_ = std::to_string(token);
        reply(id_);
      });
}
