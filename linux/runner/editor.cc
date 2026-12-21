#include "editor.h"

#include <gdk/gdkx.h>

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

void AdvanceIfNeeded(AtspiAccessible* object, int caret, int length,
                     int added) {
  int current = -1;
  int count = 0;
  if (ReadPosition(object, &current, &count) && current == caret &&
      count - length == added) {
    g_autoptr(AtspiText) text = atspi_accessible_get_text_iface(object);
    if (text) atspi_text_set_caret_offset(text, caret + added, nullptr);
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
  int caret = -1;
  int length = -1;
  const auto status = field::Inspect(object, &caret, &length);
  if (status != field::Status::kReady && status != field::Status::kAddress)
    return false;
  if (epoch == focus_epoch_) Locate(object);
  return epoch == focus_epoch_ && object == focused_;
}

std::string Editor::Begin() {
  selected_ = false;
  blocked_field_ = false;
  if (target_) return session_;
  g_autoptr(AtspiAccessible) object = Resolve();
  const auto id = Bind(object, true);
  if (id.empty() && object) {
    blocked_field_ = field::HasState(object, ATSPI_STATE_EDITABLE) ||
                     atspi_accessible_get_role(object, nullptr) ==
                         ATSPI_ROLE_PASSWORD_TEXT;
  }
  if (!id.empty()) {
    g_set_object(&origin_, object);
    g_set_object(&origin_window_, window_);
    origin_id_ = id;
    origin_caret_ = caret_;
    origin_length_ = length_;
  }
  return id;
}

std::string Editor::Bind(AtspiAccessible* object, bool starting) {
  if (!object || object != focused_ || target_) return {};
  const auto epoch = focus_epoch_;
  if (atspi_accessible_get_process_id(object, nullptr) ==
      static_cast<guint>(getpid()))
    return {};
  int caret = -1;
  int length = -1;
  const auto state = field::Inspect(object, &caret, &length);
  if (epoch != focus_epoch_ || object != focused_) return {};
  if (starting && state == field::Status::kAddress) {
    // The browser selects its entire location on first click. On an explicit
    // start only, collapse that selection and revalidate the resulting caret.
    // Revealing the scheme can increase both offsets (e.g. file://).
    // Bind only after the same field reports a collapsed caret at its end.
    if (!field::CollapseAddress(object, length) || object != focused_ ||
        !ReadPosition(object, &caret, &length) || object != focused_ ||
        caret != length) {
      selected_ = true;
      return {};
    }
  } else if (state != field::Status::kReady) {
    selected_ = state == field::Status::kSelected ||
                state == field::Status::kAddress;
    return {};
  }
  g_autoptr(AtspiEditableText) editor =
      atspi_accessible_get_editable_text_iface(object);
  if (epoch == focus_epoch_) Locate(object);
  if (epoch != focus_epoch_ || object != focused_) return {};
  needs_paste_ = !editor;
  x11_focus_ = needs_paste_ ? X11Focus() : 0;
  g_set_object(&target_, object);
  caret_ = caret;
  length_ = length;
  session_ = std::to_string(++serial_);
  return session_;
}

std::function<bool()> Editor::PasteCheck(const std::string& id, bool reconnect) {
  // Only the interval between a verified request and the first check after
  // reconnecting can contain a synthetic keyboard focus cycle.
  return [this, id, reconnect]() mutable {
    if (id != session_) return false;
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
  int caret = -1;
  int length = -1;
  return ReadPosition(object, &caret, &length) && !reactivation_ &&
         id == session_ && object == focused_ && caret == caret_ &&
         length == length_;
}

InsertResult Editor::Commit(const std::string& id, const char* text,
                            bool clipboard) {
  if (!*text || strlen(text) > 1024 * 1024) return InsertResult::kNotSent;
  if (needs_paste_) {
    if (!clipboard || !x11_focus_) return InsertResult::kNotSent;
    // WithClipboard validates on entry, after reading the previous owner
    // and again through the callback immediately before the key event.
    return WithClipboard(text, [&] { return Validate(id); }, [&] {
      if (!Validate(id)) return InsertResult::kNotSent;
      const auto window = x11_focus_;
      End(id);
      return PasteToX11Window(window);
    });
  }
  if (!Validate(id)) return InsertResult::kNotSent;
  g_autoptr(AtspiAccessible) object =
      static_cast<AtspiAccessible*>(g_object_ref(target_));
  g_autoptr(AtspiEditableText) editor =
      atspi_accessible_get_editable_text_iface(object);
  const auto size = Measure(object, text);
  if (!editor || !size.argument || !Validate(id)) return InsertResult::kNotSent;
  const int position = caret_;
  const int length = length_;
  g_autoptr(GError) error = nullptr;
  const bool inserted = atspi_editable_text_insert_text(editor, position, text,
                                                        size.argument, &error);
  if (inserted) {
    End(id);
    AdvanceIfNeeded(object, position, length, size.positions);
    return InsertResult::kInserted;
  }
  // An IPC error may mean an acknowledgement was lost. Never retry then.
  if (error) return InsertResult::kUncertain;
  if (!clipboard) return InsertResult::kNotSent;
  // Only an explicit rejection without an IPC error permits a portal fallback.
  if (!GDK_IS_X11_DISPLAY(gdk_display_get_default())) {
    if (Validate(id)) needs_paste_ = true;
    return InsertResult::kNotSent;
  }
  return WithClipboard(text, [&] { return Validate(id); }, [&] {
    if (!Validate(id) || !StillOwnsClipboard()) return InsertResult::kNotSent;
    End(id);
    return atspi_editable_text_paste_text(editor, position, &error)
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
  caret_ = -1;
  length_ = -1;
}
