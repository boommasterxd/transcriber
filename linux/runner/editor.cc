#include "editor.h"

#include <cstring>
#include <unistd.h>
#include <utility>

#include "clipboard.h"
#include "editor_field.h"
#include "editor_focus.h"
#include "editor_window.h"

G_DEFINE_AUTOPTR_CLEANUP_FUNC(AtspiAccessible, g_object_unref)
G_DEFINE_AUTOPTR_CLEANUP_FUNC(AtspiText, g_object_unref)
G_DEFINE_AUTOPTR_CLEANUP_FUNC(AtspiEditableText, g_object_unref)

namespace {
using field::ReadPosition;
using field::Toolkit;

struct InsertSize {
  int argument;
  int positions;
};

InsertSize Measure(AtspiAccessible* object, const char* text) {
  // AT-SPI specifies a byte length. Qt's bridge resizes a QString with that
  // argument and also measures its caret in UTF-16 units. Sending the UTF-8
  // byte length to Qt pads non-ASCII text with unwanted characters.
  const auto toolkit = Toolkit(object);
  if (toolkit.empty()) return {};
  if (toolkit == "Qt") {
    glong units = 0;
    g_autofree auto* utf16 =
        g_utf8_to_utf16(text, -1, nullptr, &units, nullptr);
    if (!utf16) return {};
    return {static_cast<int>(units), static_cast<int>(units)};
  }
  return {static_cast<int>(strlen(text)),
          static_cast<int>(g_utf8_strlen(text, -1))};
}

void AdvanceIfNeeded(AtspiAccessible* object, const field::Position& before,
                     int added) {
  field::Position current;
  if (ReadPosition(object, &current) && !current.Selected() &&
      current.start == before.start && current.length - before.length == added) {
    g_autoptr(AtspiText) text = atspi_accessible_get_text_iface(object);
    if (text) atspi_text_set_caret_offset(text, before.start + added, nullptr);
  }
}
}  // namespace

Editor::Editor(Invalidated invalidated, Presence presence)
    : invalidated_(std::move(invalidated)), presence_(std::move(presence)) {}

Editor::~Editor() {
  locate_ = {};
  ForgetOrigin();
  Clear();
  Listen(false);
}

AtspiAccessible* Editor::Resolve() {
  loading_ = false;
  if (!listener_ || target_) return nullptr;
  // Synchronous AT-SPI calls can dispatch new focus events. Keep the inputs
  // alive and discard the result if a different field took over meanwhile.
  const auto epoch = focus_epoch_;
  const bool had_window = window_ != nullptr;
  g_autoptr(AtspiAccessible) current = nullptr;
  g_autoptr(AtspiAccessible) window = nullptr;
  g_set_object(&current, focused_);
  g_set_object(&window, window_);
  // X focus can settle after Mutter announces its frame. If that frame is
  // still cached, rediscover the active client and verify its focused field.
  const bool decoration = field::DecorationOf(window, current);
  if (decoration) g_clear_object(&window);
  const bool direct =
      field::HasNativeFocus(current) && field::ActiveWindow(window);
  bool loading = false;
  g_autoptr(AtspiAccessible) found =
      direct ? nullptr : field::FindFocus(&window, current, &loading);
  // Chromium may announce the initial activation and this very same field
  // while answering the query. A different result is never a confirmation.
  if (epoch != focus_epoch_ || target_) return nullptr;
  if (decoration &&
      (!window || ATSPI_OBJECT(window)->app != ATSPI_OBJECT(current)->app))
    return nullptr;
  if (found || loading) {
    if (!had_window && window_ && window_ != window) return nullptr;
    g_set_object(&window_, window);
    loading_ = loading;
  }
  return CommitFocus(current, direct ? current : found);
}

AtspiAccessible* Editor::CommitFocus(AtspiAccessible* current,
                                     AtspiAccessible* object) {
  if (!object || (focused_ != current && focused_ != object) ||
      (window_ && ATSPI_OBJECT(window_)->app != ATSPI_OBJECT(object)->app))
    return nullptr;
  if (focused_ != object) verified_ = false;
  g_set_object(&focused_, object);
  return static_cast<AtspiAccessible*>(g_object_ref(object));
}

bool Editor::CanStart() {
  g_autoptr(AtspiAccessible) object = Resolve();
  if (!object) return false;
  const auto epoch = focus_epoch_;
  field::Position position;
  if (!ReadPosition(object, &position)) return false;
  if (epoch == focus_epoch_) Locate(object);
  return epoch == focus_epoch_ && object == focused_;
}

std::string Editor::Begin() {
  unsupported_selection_ = false;
  blocked_field_ = false;
  if (target_) return session_;
  g_autoptr(AtspiAccessible) object = Resolve();
  const auto id = Bind(object);
  if (id.empty() && object) {
    blocked_field_ = field::HasState(object, ATSPI_STATE_EDITABLE) ||
                     atspi_accessible_get_role(object, nullptr) ==
                         ATSPI_ROLE_PASSWORD_TEXT;
  }
  if (!id.empty()) {
    g_set_object(&origin_, object);
    g_set_object(&origin_window_, window_);
    origin_id_ = id;
    origin_position_ = position_;
  }
  return id;
}

std::string Editor::Bind(AtspiAccessible* object) {
  if (!object || object != focused_ || target_) return {};
  const auto epoch = focus_epoch_;
  if (atspi_accessible_get_process_id(object, nullptr) ==
      static_cast<guint>(getpid()))
    return {};
  field::Position position;
  const auto state = field::Inspect(object, &position);
  if (epoch != focus_epoch_ || object != focused_) return {};
  if (state != field::FieldStatus::kReady) {
    unsupported_selection_ = state == field::FieldStatus::kMultiple;
    return {};
  }
  g_autoptr(AtspiEditableText) editor =
      atspi_accessible_get_editable_text_iface(object);
  if (epoch == focus_epoch_) Locate(object);
  if (epoch != focus_epoch_ || object != focused_) return {};
  // AT-SPI InsertText cannot replace a range atomically. Let the focused
  // editor handle the selection in one paste, without deleting it first.
  needs_paste_ = !editor || position.Selected() || position.proxy;
  x11_focus_ = needs_paste_ ? X11Focus() : 0;
  g_set_object(&target_, object);
  position_ = position;
  session_ = std::to_string(++serial_);
  return session_;
}

std::function<bool()> Editor::PasteCheck(const std::string& id, bool reconnect) {
  // Only the interval between a verified request and the first check after
  // reconnecting can contain a synthetic keyboard focus cycle.
  return [this, id, reconnect]() mutable {
    if (id != session_ || (position_.proxy && id == origin_id_)) return false;
    opening_keyboard_ = false;
    if (!Validate(id)) return false;
    opening_keyboard_ = std::exchange(reconnect, false) && window_;
    return true;
  };
}

bool Editor::Validate(const std::string& id) {
  if (reactivation_ || id.empty() || id != session_ || !target_ ||
      focused_ != target_) {
    return false;
  }
  g_autoptr(AtspiAccessible) object =
      static_cast<AtspiAccessible*>(g_object_ref(target_));
  // The page can still claim focus behind the address bar, even if it
  // supports direct edits. Validate the original control in both paths.
  g_autoptr(AtspiAccessible) frame = nullptr;
  g_set_object(&frame, window_);
  const auto toolkit = Toolkit(object);
  if (toolkit.empty()) return false;
  const bool active = needs_paste_ || toolkit == "Chromium"
                          ? field::ConfirmsFocus(frame, object)
                          : field::ActiveWindow(frame);
  if (!active || frame != window_)
    return false;
  field::Position current;
  return ReadPosition(object, &current) && !reactivation_ &&
         id == session_ && object == focused_ && current == position_;
}

InsertResult Editor::Commit(const std::string& id, const char* text,
                            bool clipboard) {
  if (!*text || strlen(text) > 1024 * 1024 ||
      (position_.proxy && id == origin_id_))
    return InsertResult::kNotSent;
  if (needs_paste_) {
    if (!clipboard || !x11_focus_) return InsertResult::kNotSent;
    return PasteX11(id, text);
  }
  if (!Validate(id)) return InsertResult::kNotSent;
  g_autoptr(AtspiAccessible) object =
      static_cast<AtspiAccessible*>(g_object_ref(target_));
  g_autoptr(AtspiEditableText) editor =
      atspi_accessible_get_editable_text_iface(object);
  const auto size = Measure(object, text);
  if (!editor || !size.argument || !Validate(id)) return InsertResult::kNotSent;
  const auto position = position_;
  g_autoptr(GError) error = nullptr;
  const bool inserted = atspi_editable_text_insert_text(editor, position.start, text,
                                                        size.argument, &error);
  if (inserted) {
    End(id);
    AdvanceIfNeeded(object, position, size.positions);
    return InsertResult::kInserted;
  }
  // An IPC error may mean an acknowledgement was lost. Never retry then.
  if (error) return InsertResult::kUncertain;
  if (!clipboard) return InsertResult::kNotSent;
  // Only an explicit rejection without an IPC error permits a portal fallback.
  if (!UsesX11Clipboard()) {
    if (Validate(id)) needs_paste_ = true;
    return InsertResult::kNotSent;
  }
  return WithClipboard(X11Focus(), text, [&] { return Validate(id); }, [&] {
    if (!Validate(id) || !StillOwnsClipboard()) return InsertResult::kNotSent;
    End(id);
    return atspi_editable_text_paste_text(editor, position.start, &error)
               ? InsertResult::kInserted
               : InsertResult::kUncertain;
  });
}

void Editor::End(const std::string& id) {
  if (id.empty()) return;
  if (id == origin_id_) ForgetOrigin();
  if (id == session_) Clear();
}

void Editor::Lost() {
  if (!target_) return;
  auto id = session_;
  Clear();
  if (invalidated_) invalidated_(id);
}

void Editor::Clear() {
  opening_keyboard_ = false;
  if (reactivation_) g_source_remove(std::exchange(reactivation_, 0u));
  missed_check_ = false;
  needs_paste_ = false;
  x11_focus_ = 0;
  g_clear_object(&target_);
  session_.clear();
  position_ = {};
}
