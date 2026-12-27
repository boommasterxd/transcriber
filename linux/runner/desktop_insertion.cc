#include "desktop_host.h"

#include "channel_values.h"
#include "clipboard.h"

const char* DesktopHost::PasteProblem() const {
  if (!editor_.NeedsPaste()) return nullptr;
  if (!clipboard_) return "pasteDisabled";
  return paste_ ? paste_->Unavailable() : nullptr;
}

bool DesktopHost::WaitingForClipboard() const {
  if (prepared_id_.empty() || prepared_id_ == "app" || !editor_.NeedsPaste())
    return false;
  return paste_ ? paste_->Retiring() : X11PastePending();
}

// Give the previous paste time to finish without sending the next draft
// anywhere. A timed-out wait still has to pass the normal dispatch guards.
bool DesktopHost::WaitingToPrepare() const {
  if (!editor_.Active()) return false;
  const auto elapsed = g_get_monotonic_time() - prepared_at_;
  if (elapsed < 2500 * G_TIME_SPAN_MILLISECOND && WaitingForClipboard())
    return true;
  return elapsed < 350 * G_TIME_SPAN_MILLISECOND && editor_.ModifiersHeld();
}

void DesktopHost::Prepare(FlMethodCall* call, const std::string& original) {
  if (pending_prepare_) return Failure(call, "busy");
  const auto pressed = g_get_monotonic_time();
  const bool confirm = original.empty();
  std::string id;
  const bool allowed = confirm ? waiting_ : dictating_;
  if (allowed && gtk_window_is_active(window_)) {
    id = "app";
  } else if (allowed) {
    const bool native_origin = original != "app" && original != "unbound";
    id = editor_.Prepare(native_origin ? original : "");
    const char* problem = nullptr;
    if (!id.empty()) problem = PasteProblem();
    if (id.empty() && editor_.UnsupportedSelection()) problem = "unsupportedSelection";
    if (problem) {
      editor_.End(id);
      prepared_id_.clear();
      return Failure(call, problem);
    }
  }
  prepared_id_ = id;
  prepared_at_ = pressed;
  const bool handoff = WaitingForClipboard();
  if (!handoff && !editor_.NeedsKeyRelease(id)) return Prepared(call);
  // Keep the destination bound at key-down. Delay only the reply, so a
  // discard or expiry can still cancel before Dart hands off the draft.
  g_set_object(&pending_prepare_, call);
  prepare_wait_ = g_timeout_add(handoff ? 40 : 16, [](gpointer data) -> gboolean {
    auto* host = static_cast<DesktopHost*>(data);
    if (host->WaitingToPrepare()) return G_SOURCE_CONTINUE;
    host->prepare_wait_ = 0;
    g_autoptr(FlMethodCall) pending = g_steal_pointer(&host->pending_prepare_);
    host->Prepared(pending);
    return G_SOURCE_REMOVE;
  }, this);
}

void DesktopHost::Prepared(FlMethodCall* call) {
  g_autoptr(FlValue) result = fl_value_new_string(prepared_id_.c_str());
  Success(call, result);
}

void DesktopHost::Commit(FlMethodCall* call, FlValue* args) {
  const std::string id = Label(args, "id");
  const auto* text = Label(args, "text");
  const bool clipboard = clipboard_ && Flag(args, "clipboard");
  const bool portal = paste_ && clipboard;
  const auto done = portal && editor_.NeedsPaste()
                        ? InsertResult::kNotSent
                        : editor_.Commit(id, text, clipboard);
  if (portal && done == InsertResult::kNotSent && editor_.NeedsPaste()) {
    g_object_ref(call);
    const auto since = id == prepared_id_ ? prepared_at_ : g_get_monotonic_time();
    paste_->Paste(
        text, since, editor_.PasteCheck(id, !paste_->Active()),
        [this, id, call](InsertResult done) {
          // A restored grant learns the clipboard formats only at commit.
          const auto* problem = done == InsertResult::kNotSent && paste_->Active()
                                    ? paste_->Unavailable()
                                    : nullptr;
          editor_.End(id);
          g_autoptr(FlValue) result =
              fl_value_new_string(problem ? problem : InsertName(done));
          Success(call, result);
          g_object_unref(call);
        });
    return;
  }
  editor_.End(id);
  g_autoptr(FlValue) result = fl_value_new_string(InsertName(done));
  Success(call, result);
}
