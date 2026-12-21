#include "portal_clipboard.h"

#include "wayland_selection.h"

namespace paste {
namespace {
constexpr int kQuestionSeconds = 30;
constexpr int kExtensionSeconds = 20;
constexpr int kMaxExtensions = 10;
}  // namespace

void Clipboard::InspectKde() {
  snapshot_ = std::make_unique<WaylandSelection>();
  const auto weak = weak_from_this();
  snapshot_->Start(
      [weak](bool known) {
        auto self = weak.lock();
        if (!self || !self->reply_) return;
        if (!known) return self->LostSelection();
        self->formats_ = self->snapshot_->formats();
        if (!self->formats_) return self->Ask();
        self->Prepare();
      },
      [weak] {
        if (auto self = weak.lock()) self->LostSelection();
      });
}

void Clipboard::LostSelection() {
  // A change can arrive via either the portal or KWin, in either order.
  if (reply_) problem_ = "pasteInspect";
  Revoke();
}

void Clipboard::Ask() {
  auto check = check_;
  if (!check || !check() || !reply_ || !snapshot_ || !snapshot_->Current())
    return Finish(false);
  if (!prompt_ || !prompt_(kQuestionSeconds, true)) {
    problem_ = "pasteRich";
    return Finish(false);
  }
  asking_ = true;
  extensions_ = 0;
  question_deadline_ =
      g_get_monotonic_time() + kQuestionSeconds * G_TIME_SPAN_SECOND;
  timer_ = g_timeout_add(1000, [](gpointer data) -> gboolean {
    auto self = static_cast<Clipboard*>(data)->shared_from_this();
    if (self->UpdateQuestion()) return G_SOURCE_CONTINUE;
    self->timer_ = 0;
    self->Decide(false);
    return G_SOURCE_REMOVE;
  }, this);
}

bool Clipboard::UpdateQuestion() {
  const auto left = question_deadline_ - g_get_monotonic_time();
  return left > 0 &&
         prompt_(static_cast<int>((left + G_TIME_SPAN_SECOND - 1) /
                                  G_TIME_SPAN_SECOND),
                 extensions_ < kMaxExtensions);
}

void Clipboard::Extend() {
  if (!asking_ || extensions_ >= kMaxExtensions) return;
  auto check = check_;
  if (!check || !check() || !asking_ || !reply_ || !snapshot_ ||
      !snapshot_->Current() || g_get_monotonic_time() >= question_deadline_)
    return Decide(false);
  ++extensions_;
  question_deadline_ += kExtensionSeconds * G_TIME_SPAN_SECOND;
  if (!UpdateQuestion()) Decide(false);
}

void Clipboard::Dismiss() {
  if (!std::exchange(asking_, false)) return;
  CancelTimer();
  question_deadline_ = 0;
  prompt_(0, false);
}

void Clipboard::Decide(bool replace) {
  if (!asking_) return;
  const bool in_time = g_get_monotonic_time() < question_deadline_;
  Dismiss();
  if (!replace || !in_time) return Finish(false);
  VerifyOffer();
}

void Clipboard::VerifyOffer() {
  if (!snapshot_) return Offer();
  // Flush pending owner changes after the last read or the user's click.
  // A second offer, even one with identical MIME types, invalidates consent.
  snapshot_->Verify([weak = weak_from_this()](bool current) {
    auto self = weak.lock();
    if (!self || !self->reply_) return;
    if (!current) return self->LostSelection();
    auto check = self->check_;
    if (!check || !check() || !self->reply_) return self->Finish(false);
    if (!self->snapshot_->Current()) return self->LostSelection();
    self->snapshot_->Publishing();
    self->Offer();
  });
}

void Clipboard::RestoreKde() {
  // Closing a Plasma session clears its own offer. An empty clipboard or
  // an explicit one-time replacement needs no second clipboard source.
  served_.clear();
  if (!owned_ || previous_.empty() || !snapshot_) {
    previous_.clear();
    snapshot_.reset();
    return Finish(false);
  }
  restoring_ = true;
  snapshot_->Verify([weak = weak_from_this()](bool ok) {
    auto self = weak.lock();
    if (!self) return;
    if (!ok || !self->owned_ || !self->snapshot_->Temporary())
      return self->LostSelection();
    self->snapshot_->Restore(*self->copy_, std::move(self->previous_),
                             [weak](bool) {
      if (auto current = weak.lock()) current->LostSelection();
    });
  });
}
}  // namespace paste
