#include "editor_field.h"

#include <algorithm>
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

bool IsEditable(AtspiAccessible* object, AtspiStateSet* states,
                bool web_page = false) {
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
  // Browsers can expose a contenteditable div as a section. A generic
  // container alone is never a text destination.
  if (role == ATSPI_ROLE_SECTION)
    return web_page && atspi_state_set_contains(states, ATSPI_STATE_FOCUSABLE) &&
           atspi_state_set_contains(states, ATSPI_STATE_SELECTABLE_TEXT);
  return role == ATSPI_ROLE_ENTRY || role == ATSPI_ROLE_SPIN_BUTTON ||
         role == ATSPI_ROLE_TEXT || role == ATSPI_ROLE_DOCUMENT_TEXT ||
         role == ATSPI_ROLE_COMBO_BOX;
}

bool PrivateField(GHashTable* metadata) {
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

enum class InputKind { kBlocked, kStandard, kMonaco, kNested };

// In a rich web editor the reported offsets can count paragraphs instead of
// characters. Never use such an offset as the argument to InsertText.
bool HasNestedContent(AtspiAccessible* object, GHashTable* metadata) {
  const auto* tag = static_cast<const char*>(g_hash_table_lookup(metadata, "tag"));
  if (g_strcmp0(tag, "input") == 0 || g_strcmp0(tag, "textarea") == 0)
    return false;
  const auto toolkit = Toolkit(object);
  return (toolkit == "Chromium" || toolkit == "Gecko") &&
         atspi_accessible_get_child_count(object, nullptr) != 0;
}

InputKind InputMetadata(AtspiAccessible* object) {
  g_autoptr(GError) error = nullptr;
  g_autoptr(GHashTable) metadata =
      atspi_accessible_get_attributes(object, &error);
  if (error || !metadata || PrivateField(metadata)) return InputKind::kBlocked;
  const auto* classes =
      static_cast<const char*>(g_hash_table_lookup(metadata, "class"));
  if (HasNestedContent(object, metadata)) return InputKind::kNested;
  if (classes && IsMonacoInput(std::string_view(classes)))
    return InputKind::kMonaco;
  return InputKind::kStandard;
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

// Qt 6 includes the internal viewport of a multi-line editor in its focus
// query. Ignore only that immediate, non-interactive leaf, never a peer.
AtspiAccessible* QtEditor(AtspiAccessible* editor, AtspiAccessible* viewport) {
  if (atspi_accessible_get_role(editor, nullptr) == ATSPI_ROLE_FILLER)
    std::swap(editor, viewport);
  if (atspi_accessible_get_role(editor, nullptr) != ATSPI_ROLE_TEXT ||
      atspi_accessible_get_role(viewport, nullptr) != ATSPI_ROLE_FILLER ||
      !HasState(editor, ATSPI_STATE_MULTI_LINE))
    return nullptr;
  g_autoptr(AtspiAccessible) parent =
      atspi_accessible_get_parent(viewport, nullptr);
  if (parent != editor || atspi_accessible_get_child_count(viewport, nullptr) != 0)
    return nullptr;
  g_autoptr(AtspiStateSet) states = FreshStates(viewport);
  g_autoptr(AtspiText) text = atspi_accessible_get_text_iface(viewport);
  if (!states || text || !atspi_state_set_contains(states, ATSPI_STATE_FOCUSED) ||
      atspi_state_set_contains(states, ATSPI_STATE_FOCUSABLE) ||
      atspi_state_set_contains(states, ATSPI_STATE_EDITABLE) ||
      atspi_state_set_contains(states, ATSPI_STATE_DEFUNCT))
    return nullptr;
  return editor;
}

}  // namespace

AtspiAccessible* ResolveDualFocus(AtspiAccessible* frame, AtspiAccessible* first,
                                  AtspiAccessible* second) {
  const auto toolkit = Toolkit(frame);
  if (toolkit == "Qt") return QtEditor(first, second);
  if (toolkit != "Chromium") return nullptr;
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
  if (!atspi_state_set_contains(states, ATSPI_STATE_FOCUSED))
    return FocusState::kInactive;
  const auto toolkit = Toolkit(object);
  if (toolkit.empty()) return FocusState::kUnavailable;
  const bool check_page =
      toolkit == "Chromium" ||
      (toolkit == "Gecko" &&
       atspi_accessible_get_role(object, nullptr) == ATSPI_ROLE_SECTION);
  const auto location = check_page ? Locate(object) : Location::kOther;
  if (location == Location::kUnknown ||
      !IsEditable(object, states, location == Location::kPage))
    return FocusState::kInactive;
  return FocusState::kActive;
}

// Only offsets and properties cross the accessibility boundary. AT-SPI's
// GetSelection returns two integers, never the selected or surrounding text.
static FieldStatus ReadOffsets(AtspiAccessible* object, Position* position) {
  const auto kind = InputMetadata(object);
  if (kind == InputKind::kBlocked) return FieldStatus::kBlocked;
  g_autoptr(AtspiText) text = atspi_accessible_get_text_iface(object);
  g_autoptr(AtspiEditableText) editor =
      atspi_accessible_get_editable_text_iface(object);
  if (!text) return FieldStatus::kBlocked;
  if (!editor && Toolkit(object) != "Chromium") return FieldStatus::kBlocked;
  g_autoptr(GError) error = nullptr;
  const int count = atspi_text_get_n_selections(text, &error);
  if (error || count < 0) return FieldStatus::kBlocked;
  if (count > 1) return FieldStatus::kMultiple;
  position->length = atspi_text_get_character_count(text, &error);
  if (error || position->length < 0) return FieldStatus::kBlocked;
  position->proxy = kind == InputKind::kNested ||
                    (!position->length && kind == InputKind::kMonaco);
  if (!count) {
    position->start = position->end = atspi_text_get_caret_offset(text, &error);
  } else {
    auto* range = atspi_text_get_selection(text, 0, &error);
    if (!range) return FieldStatus::kBlocked;
    position->start = std::min(range->start_offset, range->end_offset);
    position->end = std::max(range->start_offset, range->end_offset);
    g_boxed_free(ATSPI_TYPE_RANGE, range);
  }
  if (error || position->start < 0 || position->end > position->length)
    return FieldStatus::kBlocked;
  return FieldStatus::kReady;
}

FieldStatus Inspect(AtspiAccessible* object, Position* position) {
  if (CheckFocus(object) != FocusState::kActive) return FieldStatus::kBlocked;
  return ReadOffsets(object, position);
}

bool CanReturn(AtspiAccessible* object, AtspiAccessible* frame,
               const Position& position) {
  // Browsers can expose fields in inactive tabs as showing. Never pull a
  // web view, toolbar or a different window into focus.
  const auto toolkit = Toolkit(object);
  if (!frame || (toolkit != "gtk" && toolkit != "GTK" && toolkit != "Qt"))
    return false;
  g_autoptr(AtspiStateSet) states = FreshStates(object);
  if (!IsEditable(object, states) ||
      !HasState(object, ATSPI_STATE_SHOWING) ||
      !HasState(object, ATSPI_STATE_VISIBLE) ||
      !HasState(object, ATSPI_STATE_FOCUSABLE) ||
      Locate(object, frame) != Location::kOther)
    return false;
  Position current;
  return ReadOffsets(object, &current) == FieldStatus::kReady && current == position;
}

bool ReadPosition(AtspiAccessible* object, Position* position) {
  return Inspect(object, position) == FieldStatus::kReady;
}
}  // namespace field
