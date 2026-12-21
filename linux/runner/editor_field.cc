#include "editor_field.h"

#include <cstring>

#include "editor_window.h"
#include "field_identifier.h"

G_DEFINE_AUTOPTR_CLEANUP_FUNC(AtspiAccessible, g_object_unref)
G_DEFINE_AUTOPTR_CLEANUP_FUNC(AtspiStateSet, g_object_unref)
G_DEFINE_AUTOPTR_CLEANUP_FUNC(AtspiText, g_object_unref)
G_DEFINE_AUTOPTR_CLEANUP_FUNC(AtspiEditableText, g_object_unref)

namespace field {
namespace {
AtspiStateSet* FreshStates(AtspiAccessible* object) {
  atspi_accessible_clear_cache_single(object);
  return atspi_accessible_get_state_set(object);
}

bool IsEditable(AtspiAccessible* object, AtspiStateSet* states) {
  if (!states || !atspi_state_set_contains(states, ATSPI_STATE_EDITABLE) ||
      !atspi_state_set_contains(states, ATSPI_STATE_SENSITIVE) ||
      atspi_state_set_contains(states, ATSPI_STATE_READ_ONLY) ||
      atspi_state_set_contains(states, ATSPI_STATE_DEFUNCT)) {
    return false;
  }
  const auto role = atspi_accessible_get_role(object, nullptr);
  if (!atspi_state_set_contains(states, ATSPI_STATE_ENABLED)) {
    // GTK 4 exposes search boxes as ENTRY without ENABLED. A single-line
    // TEXT, however, can also be a masked GtkEntry with visibility=false.
    return Toolkit(object) == "GTK" &&
           (role == ATSPI_ROLE_ENTRY || role == ATSPI_ROLE_SPIN_BUTTON ||
            (role == ATSPI_ROLE_TEXT &&
             atspi_state_set_contains(states, ATSPI_STATE_MULTI_LINE)));
  }
  return role == ATSPI_ROLE_ENTRY || role == ATSPI_ROLE_SPIN_BUTTON ||
         role == ATSPI_ROLE_TEXT || role == ATSPI_ROLE_DOCUMENT_TEXT ||
         role == ATSPI_ROLE_COMBO_BOX;
}

bool PrivateField(AtspiAccessible* object) {
  g_autoptr(GError) error = nullptr;
  g_autoptr(GHashTable) metadata =
      atspi_accessible_get_attributes(object, &error);
  if (error || !metadata) return true;
  for (const char* key : {"password", "private", "sensitive", "protected"}) {
    const auto* hint =
        static_cast<const char*>(g_hash_table_lookup(metadata, key));
    if (hint && g_ascii_strcasecmp(hint, "false") && strcmp(hint, "0"))
      return true;
  }
  // Numeric input alone does not distinguish an amount from a PIN.
  for (const char* key : {"type", "text-input-type", "input-purpose", "id",
                          "inputmode", "autocomplete", "input-hints"}) {
    const auto* hint =
        static_cast<const char*>(g_hash_table_lookup(metadata, key));
    if (!hint) continue;
    if (ProtectedFieldId(std::string_view(hint))) return true;
    if (g_str_equal(key, "id")) continue;
    g_autofree char* lower = g_ascii_strdown(hint, -1);
    for (const char* term : {"private", "sensitive"}) {
      if (strstr(lower, term)) return true;
    }
  }
  return false;
}

enum class Location { kUnknown, kPage, kToolbar, kOther };

Location InActiveFrame(AtspiAccessible* parent, AtspiAccessible* frame,
                       bool needs_document, bool page, bool toolbar) {
  if (needs_document || (frame && parent != frame) || !ActiveWindow(parent))
    return Location::kUnknown;
  if (page) return Location::kPage;
  return toolbar ? Location::kToolbar : Location::kOther;
}

// A page can name a widget after the address bar or contain its own toolbar.
// Establish which side of the web document boundary the control belongs to.
Location Locate(AtspiAccessible* object, AtspiAccessible* frame = nullptr) {
  bool page =
      atspi_accessible_get_role(object, nullptr) == ATSPI_ROLE_DOCUMENT_WEB;
  bool toolbar = false;
  bool needs_document = false;
  g_autoptr(AtspiAccessible) parent =
      atspi_accessible_get_parent(object, nullptr);
  for (int i = 0; parent && i < 48; ++i) {
    const auto role = atspi_accessible_get_role(parent, nullptr);
    if (role == ATSPI_ROLE_INVALID) return Location::kUnknown;
    if (role == ATSPI_ROLE_DOCUMENT_WEB) {
      page = true;
      needs_document = false;
    }
    if (role == ATSPI_ROLE_TOOL_BAR) toolbar = true;
    // An ARIA dialog is part of the page, not a separately active window.
    // Only cross it if a web document leads back to the active frame.
    if (role == ATSPI_ROLE_DIALOG && !ActiveWindow(parent)) {
      needs_document = true;
    } else if (role == ATSPI_ROLE_FRAME || role == ATSPI_ROLE_DIALOG ||
               role == ATSPI_ROLE_WINDOW) {
      return InActiveFrame(parent, frame, needs_document, page, toolbar);
    }
    auto* next = atspi_accessible_get_parent(parent, nullptr);
    g_object_unref(parent);
    parent = next;
  }
  return Location::kUnknown;
}

bool AddressBar(AtspiAccessible* object) {
  if (atspi_accessible_get_role(object, nullptr) != ATSPI_ROLE_ENTRY)
    return false;
  g_autoptr(GHashTable) metadata =
      atspi_accessible_get_attributes(object, nullptr);
  if (!metadata || g_hash_table_contains(metadata, "tag")) return false;
  const auto* name =
      static_cast<const char*>(g_hash_table_lookup(metadata, "class"));
  return g_strcmp0(name, "BraveOmniboxViewViews") == 0 ||
         g_strcmp0(name, "OmniboxViewViews") == 0;
}

bool FullAddress(AtspiAccessible* object, AtspiText* text, int length) {
  if (!length || !AddressBar(object) || Locate(object) != Location::kToolbar)
    return false;
  auto* range = atspi_text_get_selection(text, 0, nullptr);
  if (!range) return false;
  const bool full = range->start_offset == 0 && range->end_offset == length;
  g_boxed_free(ATSPI_TYPE_RANGE, range);
  return full;
}
}  // namespace

AtspiAccessible* BrowserFocus(AtspiAccessible* frame, AtspiAccessible* first,
                              AtspiAccessible* second) {
  if (Toolkit(frame) != "Chromium") return nullptr;
  const auto left = Locate(first, frame);
  const auto right = Locate(second, frame);
  if (left == Location::kToolbar && right == Location::kPage &&
      AddressBar(first))
    return first;
  if (right == Location::kToolbar && left == Location::kPage &&
      AddressBar(second))
    return second;
  return nullptr;
}

FocusState CheckFocus(AtspiAccessible* object) {
  if (!object) return FocusState::kInactive;
  g_autoptr(AtspiStateSet) states = FreshStates(object);
  if (!states || atspi_state_set_is_empty(states))
    return FocusState::kUnavailable;
  if (!atspi_state_set_contains(states, ATSPI_STATE_FOCUSED) ||
      !IsEditable(object, states))
    return FocusState::kInactive;
  const auto toolkit = Toolkit(object);
  if (toolkit.empty()) return FocusState::kUnavailable;
  if (toolkit == "Chromium" && Locate(object) == Location::kUnknown)
    return FocusState::kInactive;
  return FocusState::kActive;
}

// Only offsets and properties cross the accessibility boundary. AT-SPI's
// GetSelection returns two integers, never the selected or surrounding text.
static Status Position(AtspiAccessible* object, int* caret, int* length) {
  g_autoptr(AtspiText) text = atspi_accessible_get_text_iface(object);
  g_autoptr(AtspiEditableText) editor =
      atspi_accessible_get_editable_text_iface(object);
  if (!text) return Status::kBlocked;
  if (!editor && Toolkit(object) != "Chromium") return Status::kBlocked;
  g_autoptr(GError) error = nullptr;
  const int count = atspi_text_get_n_selections(text, &error);
  if (error || count < 0) return Status::kBlocked;
  *length = atspi_text_get_character_count(text, &error);
  if (error || *length < 0) return Status::kBlocked;
  if (count > 0) {
    if (count == 1 && Toolkit(object) == "Chromium" &&
        FullAddress(object, text, *length))
      return Status::kAddress;
    return Status::kSelected;
  }
  *caret = atspi_text_get_caret_offset(text, &error);
  if (error || *caret < 0 || *caret > *length) return Status::kBlocked;
  return Status::kReady;
}

Status Inspect(AtspiAccessible* object, int* caret, int* length) {
  if (CheckFocus(object) != FocusState::kActive || PrivateField(object))
    return Status::kBlocked;
  return Position(object, caret, length);
}

bool CanReturn(AtspiAccessible* object, AtspiAccessible* frame, int caret,
               int length) {
  // Browsers can expose fields in inactive tabs as showing. Never pull a
  // web view, toolbar or a different window into focus.
  const auto toolkit = Toolkit(object);
  if (!frame || (toolkit != "gtk" && toolkit != "GTK" && toolkit != "Qt"))
    return false;
  g_autoptr(AtspiStateSet) states = FreshStates(object);
  if (!IsEditable(object, states) || PrivateField(object) ||
      !HasState(object, ATSPI_STATE_SHOWING) ||
      !HasState(object, ATSPI_STATE_VISIBLE) ||
      !HasState(object, ATSPI_STATE_FOCUSABLE) ||
      Locate(object, frame) != Location::kOther)
    return false;
  int cursor = -1;
  int count = -1;
  return Position(object, &cursor, &count) == Status::kReady &&
         cursor == caret && count == length;
}

bool ReadPosition(AtspiAccessible* object, int* caret, int* length) {
  return Inspect(object, caret, length) == Status::kReady;
}

bool CollapseAddress(AtspiAccessible* object, int length) {
  g_autoptr(AtspiText) text = atspi_accessible_get_text_iface(object);
  return text && FullAddress(object, text, length) &&
         atspi_text_set_caret_offset(text, length, nullptr);
}
}  // namespace field
