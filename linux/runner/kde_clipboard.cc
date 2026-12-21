#include "portal_clipboard.h"

#include "wayland_selection.h"

namespace paste {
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
  ++generation_;
  owned_ = false;
  CancelTimer();
  snapshot_.reset();
  previous_.clear();
  served_.clear();
  restoring_ = false;
  if (reply_) problem_ = "pasteInspect";
  Finish(false);
}

void Clipboard::Ask() {
  auto check = check_;
  if (!check || !check() || !reply_) return Finish(false);
  if (!prompt_ || !prompt_(true)) {
    problem_ = "pasteRich";
    return Finish(false);
  }
  asking_ = true;
  timer_ = g_timeout_add_seconds(30, [](gpointer data) -> gboolean {
    auto self = static_cast<Clipboard*>(data)->shared_from_this();
    self->timer_ = 0;
    self->Decide(false);
    return G_SOURCE_REMOVE;
  }, this);
}

void Clipboard::Dismiss() {
  if (!std::exchange(asking_, false)) return;
  CancelTimer();
  prompt_(false);
}

void Clipboard::Decide(bool replace) {
  if (!asking_) return;
  Dismiss();
  if (!replace) return Finish(false);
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
