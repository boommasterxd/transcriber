#include "portal_clipboard.h"

#include "gnome_selection.h"
#include "wayland_selection.h"
#include "xwayland_display.h"

#include <cstring>
#include <utility>

namespace paste {

Clipboard::Clipboard(GDBusConnection* bus, std::string session,
                     std::weak_ptr<Keyboard> keyboard,
                     std::shared_ptr<WaylandCopy> copy, Prompt prompt)
    : bus_(bus),
      keyboard_(std::move(keyboard)),
      session_(std::move(session)),
      copy_(std::move(copy)),
      prompt_(std::move(prompt)) {}

Clipboard::~Clipboard() {
  CancelTimer();
  Finish(false);
}

void Clipboard::Revoke() {
  ++generation_;
  owned_ = false;
  CancelTimer();
  snapshot_.reset();
  previous_.clear();
  served_.clear();
  restoring_ = false;
  Finish(false);
}

void Clipboard::Formats(const char* const* types, gsize count) {
  inspected_ = true;
  formats_ = Plan(types, count);
}

void Clipboard::Inspect(GtkWindow* parent) {
  // Some portals omit the initial offer. A failed GTK query does not prove
  // that the clipboard is empty, even when our window has keyboard focus.
  if (copy_ || inspected_ || !gtk_window_is_active(parent)) return;
  auto* board = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
  g_autofree GdkAtom* targets = nullptr;
  gint count = 0;
  const auto available =
      gtk_clipboard_wait_for_targets(board, &targets, &count);
  if (inspected_ || !gtk_window_is_active(parent)) return;
  if (available && count > 0) TargetsFound(targets, count);
}

void Clipboard::Discover(std::function<void()> ready) {
  // KWin may not mirror a native owner into XWayland.
  if (copy_ || inspected_) return ready();
  auto* display = XWaylandDisplay();
  if (!display) return ready();
  // Only after portal approval. Read actual bytes exclusively via the
  // portal. An owner-change event always supersedes this snapshot.
  using Probe = std::pair<std::weak_ptr<Clipboard>, std::function<void()>>;
  gtk_clipboard_request_targets(
      gtk_clipboard_get_for_display(display, GDK_SELECTION_CLIPBOARD),
      [](GtkClipboard* board, GdkAtom* types, gint count, gpointer data) {
        std::unique_ptr<Probe> probe(static_cast<Probe*>(data));
        auto self = probe->first.lock();
        if (!self) return;
        if (self->inspected_) return probe->second();
        if (types && count > 0) {
          self->TargetsFound(types, count);
          return probe->second();
        }
        CheckGnomeEmpty(gtk_clipboard_get_display(board),
                        [weak = probe->first, done = std::move(probe->second)](
                            bool empty) {
          auto current = weak.lock();
          if (!current) return;
          if (empty && !current->inspected_) current->Formats(nullptr, 0);
          done();
        });
      },
      new Probe(weak_from_this(), std::move(ready)));
}

void Clipboard::TargetsFound(GdkAtom* targets, int count) {
  if (count < 0 || count > kMaxTypes) {
    inspected_ = true;
    formats_.reset();
    return;
  }
  g_auto(GStrv) names = g_new0(char*, count + 1);
  for (int i = 0; i < count; ++i) names[i] = gdk_atom_name(targets[i]);
  Formats(names, count);
}

const char* Clipboard::Unavailable() const {
  if (copy_) return problem_;
  if (!inspected_) return "pasteInspect";
  if (!formats_) return "pasteRich";
  return nullptr;
}

void Clipboard::Changed(GVariant* options) {
  gboolean owner = FALSE;
  g_variant_lookup(options, "session_is_owner", "b", &owner);
  const bool was_owner = std::exchange(owned_, owner);
  if (owner) {
    if (!reply_ || !pending_.empty() || served_.empty() || sending_) return;
    if (!snapshot_) return Deliver();
    if (was_owner) return;
    // The portal and KWin use different connections. Drain queued selection
    // changes before sending Ctrl+V, including a new copy with identical text.
    return snapshot_->Verify([weak = weak_from_this()](bool ok) {
      auto self = weak.lock();
      if (!self || !self->reply_) return;
      if (!ok || !self->snapshot_->Temporary()) return self->LostSelection();
      self->Deliver();
    });
  }
  if (copy_) return LostSelection();
  ++generation_;
  CancelTimer();
  served_.clear();
  previous_.clear();
  g_autoptr(GVariant) formats =
      g_variant_lookup_value(options, "mime_types", G_VARIANT_TYPE("as"));
  if (!formats || g_variant_n_children(formats) > kMaxTypes) {
    inspected_ = formats != nullptr;
    formats_.reset();
    return Finish(false);
  }
  gsize count = 0;
  g_autofree const char** types = g_variant_get_strv(formats, &count);
  Formats(types, count);
  Finish(false);
}

void Clipboard::Paste(const char* text, gint64 since, Check check, Reply reply) {
  if (reply_ || timer_ || Unavailable() || !*text || strlen(text) > kLimit ||
      !check()) {
    reply(InsertResult::kNotSent);
    return;
  }
  check_ = std::move(check);
  reply_ = std::move(reply);
  pending_ = text;
  // Portals deactivate on release of the main key. The shortcut's modifiers
  // can still be down. Let them settle before offering the clipboard or
  // pressing Ctrl+V, then verify the exact field and selection again.
  // Count time spent validating the target and finalizing the transcript.
  // Never skip the recheck or shorten the modifier release window.
  const auto elapsed = (g_get_monotonic_time() - since) / 1000;
  if (elapsed >= 140) return Prepare();
  timer_ = g_timeout_add(
      static_cast<guint>(140 - MAX(elapsed, 0)),
      [](gpointer data) -> gboolean {
        auto self = static_cast<Clipboard*>(data)->shared_from_this();
        self->timer_ = 0;
        self->Prepare();
        return G_SOURCE_REMOVE;
      },
      this);
}

void Clipboard::Prepare(size_t index) {
  auto check = check_;
  if (!check || !check() || !reply_) return Finish(false);
  if (copy_ && !snapshot_) return InspectKde();
  if (snapshot_ && !snapshot_->Current()) return LostSelection();
  if (!formats_) return Finish(false);
  if (owned_) previous_ = served_;
  if (owned_ || index == formats_->size()) return VerifyOffer();
  const auto type = formats_->at(index);
  Receive(bus_, session_, type,
          [weak = weak_from_this(), token = generation_, index, type](Content data) {
            auto self = weak.lock();
            if (!self || token != self->generation_) return;
            if (!data) {
              self->formats_.reset();
              if (self->copy_) self->problem_ = "pasteInspect";
              return self->Finish(false);
            }
            Save(self->previous_, type, std::move(data));
            self->Prepare(index + 1);
          });
}

void Clipboard::Offer() {
  served_.clear();
  auto text = std::make_shared<std::string>(std::move(pending_));
  served_[kText] = served_[kPlain] = std::move(text);
  served_[kSecret] = std::make_shared<std::string>("secret");
  pending_.clear();
  Arm(1800);
  Publish();
}

void Clipboard::Publish() {
  ++generation_;
  GVariantBuilder options;
  g_variant_builder_init(&options, G_VARIANT_TYPE_VARDICT);
  GVariantBuilder types;
  g_variant_builder_init(&types, G_VARIANT_TYPE("as"));
  for (const auto& entry : served_)
    g_variant_builder_add(&types, "s", entry.first.c_str());
  g_variant_builder_add(&options, "{sv}", "mime_types",
                        g_variant_builder_end(&types));
  g_dbus_connection_call(bus_, kBus, kPath, kClipboard, "SetSelection",
                         g_variant_new("(oa{sv})", session_.c_str(), &options),
                         nullptr, G_DBUS_CALL_FLAGS_NONE, 1500, nullptr,
                         nullptr, nullptr);
}

void Clipboard::Deliver() {
  auto check = check_;
  if (!check || !check() || !reply_) return Restore();
  CancelTimer();
  auto keys = keyboard_.lock();
  if (!keys || !keys->Paste()) return Restore();
  sending_ = true;
  Arm(1300);
}

void Clipboard::Finish(bool delivered) {
  Dismiss();
  const auto failed = sending_ ? InsertResult::kUncertain : InsertResult::kNotSent;
  sending_ = false;
  check_ = {};
  if (!pending_.empty()) {
    previous_.clear();
    snapshot_.reset();
  }
  pending_.clear();
  if (auto result = std::exchange(reply_, {}))
    result(delivered ? InsertResult::kInserted : failed);
}

void Clipboard::Transfer(const char* type, guint serial) {
  if (writers_ >= 4 || (handoff_until_ &&
                        g_get_monotonic_time() >= handoff_until_)) {
    Complete(bus_, session_, serial, false);
    return;
  }
  const auto found = served_.find(type);
  Content data = found == served_.end() ? nullptr : found->second;
  ++writers_;
  const bool text = data && !g_str_equal(type, kSecret) && sending_;
  Provide(bus_, session_, serial, std::move(data),
          [weak = weak_from_this(), token = generation_, text](bool ok) {
            auto self = weak.lock();
            if (!self) return;
            --self->writers_;
            if (!text || !ok || !self->sending_ || token != self->generation_)
              return;
            self->CancelTimer();
            self->Arm(320);
            self->Finish(true);
          });
}

void Clipboard::Arm(guint milliseconds) {
  timer_ = g_timeout_add(
      milliseconds,
      [](gpointer data) -> gboolean {
        auto self = static_cast<Clipboard*>(data)->shared_from_this();
        self->timer_ = 0;
        self->Restore();
        return G_SOURCE_REMOVE;
      },
      this);
}

void Clipboard::CancelTimer() {
  if (timer_) g_source_remove(timer_);
  timer_ = 0;
}

void Clipboard::Restore() {
  CancelTimer();
  if (copy_) return RestoreKde();
  if (!owned_) {
    served_.clear();
    previous_.clear();
    return Finish(false);
  }
  served_ = std::exchange(previous_, {});
  // Mutter rejects offers without MIME types. Restore a previously empty
  // selection as zero bytes of text instead of retaining the last draft.
  if (served_.empty()) Save(served_, kText, std::make_shared<std::string>());
  // The compositor or clipboard manager needs time to request the restored
  // offer before closing the session removes our selection source.
  handoff_until_ = g_get_monotonic_time() + 2 * G_TIME_SPAN_SECOND;
  Publish();
  Finish(false);
}
}  // namespace paste
