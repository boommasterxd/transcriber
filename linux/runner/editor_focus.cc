#include "editor_focus.h"

#include "editor_field.h"
#include "editor_window.h"

G_DEFINE_AUTOPTR_CLEANUP_FUNC(AtspiAccessible, g_object_unref)
G_DEFINE_AUTOPTR_CLEANUP_FUNC(AtspiStateSet, g_object_unref)
G_DEFINE_AUTOPTR_CLEANUP_FUNC(AtspiCollection, g_object_unref)
G_DEFINE_AUTOPTR_CLEANUP_FUNC(AtspiMatchRule, g_object_unref)

namespace field {
namespace {
// libatspi dispatches events on the GTK thread. Limit both the number of
// top-level objects and the wait for unresponsive accessibility bridges.
constexpr guint kMaxWidgets = 256;
constexpr int kLookupMs = 40;
// Only an already bound window gets a longer budget at stop and before
// dispatch. No extra delay is scheduled when the editor answers promptly.
constexpr int kConfirmMs = 120;

template <typename T>
void Release(gpointer data) {
  g_clear_object(static_cast<T**>(data));
}

// Chromium can expose just the top-level frame until an assistive client
// asks for its relationships. GetRelationSet returns references, no text.
// The browser publishes its controls on a later turn of its event loop.
bool RequestBrowserFields(AtspiAccessible* frame) {
  if (atspi_accessible_get_role(frame, nullptr) != ATSPI_ROLE_FRAME ||
      Toolkit(frame) != "Chromium")
    return false;
  g_autoptr(GArray) relations =
      atspi_accessible_get_relation_set(frame, nullptr);
  if (!relations) return false;
  g_array_set_clear_func(relations, Release<AtspiRelation>);
  return true;
}

GArray* Match(AtspiCollection* collection, AtspiMatchRule* rule, int limit) {
  auto* matches = atspi_collection_get_matches(
      collection, rule, ATSPI_Collection_SORT_ORDER_CANONICAL, limit, TRUE,
      nullptr);
  if (matches) g_array_set_clear_func(matches, Release<AtspiAccessible>);
  return matches;
}

GArray* MatchFocus(AtspiCollection* collection, int limit = 3) {
  g_autoptr(AtspiStateSet) states = atspi_state_set_new(nullptr);
  atspi_state_set_add(states, ATSPI_STATE_FOCUSED);
  // Ask the active application's bridge for focus, never enumerate document
  // contents. Chromium can report both its address bar and a web field.
  constexpr auto all = ATSPI_Collection_MATCH_ALL;
  g_autoptr(AtspiMatchRule) rule = atspi_match_rule_new(
      states, all, nullptr, all, nullptr, all, nullptr, all, FALSE);
  return Match(collection, rule, limit);
}

AtspiAccessible* FirstPage(AtspiCollection* collection) {
  auto role = ATSPI_ROLE_DOCUMENT_WEB;
  g_autoptr(GArray) roles = g_array_new(FALSE, FALSE, sizeof(role));
  g_array_append_val(roles, role);
  constexpr auto all = ATSPI_Collection_MATCH_ALL;
  g_autoptr(AtspiMatchRule) rule =
      atspi_match_rule_new(nullptr, all, nullptr, all, roles,
                           ATSPI_Collection_MATCH_ANY, nullptr, all, FALSE);
  g_autoptr(GArray) pages = Match(collection, rule, 1);
  if (!pages || !pages->len) return nullptr;
  auto* page = g_array_index(pages, AtspiAccessible*, 0);
  return page ? static_cast<AtspiAccessible*>(g_object_ref(page)) : nullptr;
}

// Query only the browser controls outside a document whose focused field
// is already known. A full query makes the ATK bridge walk every paragraph
// in the page, including on each pre-paste check.
AtspiAccessible* PageOf(AtspiAccessible* frame, AtspiAccessible* field,
                        gint64 deadline) {
  if (!field || ATSPI_OBJECT(field)->app != ATSPI_OBJECT(frame)->app ||
      !HasState(field, ATSPI_STATE_FOCUSED))
    return nullptr;
  g_autoptr(AtspiAccessible) page = nullptr;
  g_autoptr(AtspiAccessible) node = atspi_accessible_get_parent(field, nullptr);
  for (int i = 0; node && i < 48 && g_get_monotonic_time() < deadline; ++i) {
    if (node == frame) return g_steal_pointer(&page);
    if (atspi_accessible_get_role(node, nullptr) == ATSPI_ROLE_DOCUMENT_WEB)
      g_set_object(&page, node);
    auto* parent = atspi_accessible_get_parent(node, nullptr);
    g_object_unref(node);
    node = parent;
  }
  return nullptr;
}

bool CheckBranch(AtspiAccessible* branch, GArray* matches) {
  if (HasState(branch, ATSPI_STATE_FOCUSED)) {
    g_object_ref(branch);
    g_array_append_val(matches, branch);
    return matches->len <= 2;
  }
  const int count = atspi_accessible_get_child_count(branch, nullptr);
  if (count < 1) return count == 0;
  g_autoptr(AtspiCollection) collection =
      atspi_accessible_get_collection_iface(branch);
  if (!collection) return false;
  g_autoptr(GArray) peers = MatchFocus(collection);
  if (!peers) return false;
  if (peers->len + matches->len > 2) return false;
  for (guint i = 0; i < peers->len; ++i) {
    auto* peer = g_array_index(peers, AtspiAccessible*, i);
    if (!peer) return false;
    g_object_ref(peer);
    g_array_append_val(matches, peer);
  }
  return true;
}

GArray* OutsidePage(AtspiAccessible* frame, AtspiAccessible* page,
                    AtspiAccessible* current, gint64 deadline) {
  g_autoptr(GArray) matches =
      g_array_new(FALSE, FALSE, sizeof(AtspiAccessible*));
  g_array_set_clear_func(matches, Release<AtspiAccessible>);
  if (current) {
    g_object_ref(current);
    g_array_append_val(matches, current);
  }
  g_autoptr(AtspiAccessible) node = nullptr;
  g_set_object(&node, page);
  int remaining = kMaxWidgets;
  while (node != frame && g_get_monotonic_time() < deadline) {
    g_autoptr(AtspiAccessible) parent =
        atspi_accessible_get_parent(node, nullptr);
    if (!parent || (parent != frame && HasState(parent, ATSPI_STATE_FOCUSED)))
      return nullptr;
    const int count = atspi_accessible_get_child_count(parent, nullptr);
    if (count < 1 || count > remaining) return nullptr;
    remaining -= count;
    bool found = false;
    for (int i = 0; i < count; ++i) {
      if (g_get_monotonic_time() >= deadline) return nullptr;
      g_autoptr(AtspiAccessible) child =
          atspi_accessible_get_child_at_index(parent, i, nullptr);
      if (!child) return nullptr;
      if (child == node)
        found = true;
      else if (!CheckBranch(child, matches))
        return nullptr;
    }
    if (!found) return nullptr;
    g_set_object(&node, parent);
  }
  if (node != frame) return nullptr;
  return g_steal_pointer(&matches);
}

bool AppendChildren(AtspiAccessible* widget, GPtrArray* widgets,
                    gint64 deadline) {
  const int count = atspi_accessible_get_child_count(widget, nullptr);
  if (count < 0 || static_cast<guint>(count) > kMaxWidgets - widgets->len)
    return false;
  for (int i = 0; i < count; ++i) {
    if (g_get_monotonic_time() >= deadline) return false;
    auto* child = atspi_accessible_get_child_at_index(widget, i, nullptr);
    if (!child) return false;
    g_ptr_array_add(widgets, child);
  }
  return true;
}

// GTK 4 and some Qt bridges do not implement Collection. Inspect only
// widget states inside the active native window. Never walk a web document.
GArray* WidgetFocus(AtspiAccessible* window, gint64 deadline) {
  const auto toolkit = Toolkit(window);
  if (toolkit != "GTK" && toolkit != "gtk" && toolkit != "Qt") return nullptr;
  g_autoptr(GPtrArray) widgets = g_ptr_array_new_with_free_func(g_object_unref);
  g_ptr_array_add(widgets, g_object_ref(window));
  AtspiAccessible* focused = nullptr;
  for (guint i = 0; i < widgets->len; ++i) {
    if (g_get_monotonic_time() >= deadline) return nullptr;
    auto* widget = static_cast<AtspiAccessible*>(g_ptr_array_index(widgets, i));
    if (i && HasState(widget, ATSPI_STATE_FOCUSED)) {
      if (focused) return nullptr;
      focused = widget;
      continue;
    }
    if (atspi_accessible_get_role(widget, nullptr) == ATSPI_ROLE_DOCUMENT_WEB)
      continue;
    if (!AppendChildren(widget, widgets, deadline)) return nullptr;
  }
  if (!focused) return nullptr;
  auto* matches = g_array_new(FALSE, FALSE, sizeof(AtspiAccessible*));
  g_array_set_clear_func(matches, Release<AtspiAccessible>);
  g_object_ref(focused);
  return g_array_append_val(matches, focused);
}

GArray* WindowMatches(AtspiAccessible* active, AtspiAccessible* current,
                      gint64 deadline) {
  g_autoptr(AtspiCollection) collection =
      atspi_accessible_get_collection_iface(active);
  if (!collection) return WidgetFocus(active, deadline);
  if (Toolkit(active) != "Chromium") return MatchFocus(collection);
  g_autoptr(AtspiAccessible) page = PageOf(active, current, deadline);
  if (page) return OutsidePage(active, page, current, deadline);
  if (g_get_monotonic_time() >= deadline) return nullptr;
  // When the page has not announced a field, check the browser's own
  // controls before asking its renderer to search for a missed focus.
  page = FirstPage(collection);
  if (page) {
    g_autoptr(GArray) native = OutsidePage(active, page, nullptr, deadline);
    if (!native || native->len) return g_steal_pointer(&native);
    // The toolbar and all other branches have already been checked. Asking
    // Chromium for additional matches here walks the rest of the document,
    // even when its focused control is the very first item on a long page.
    g_autoptr(AtspiCollection) document =
        atspi_accessible_get_collection_iface(page);
    if (!document || g_get_monotonic_time() >= deadline) return nullptr;
    g_autoptr(GArray) fields = MatchFocus(document, 1);
    if (fields && fields->len) {
      auto* field = g_array_index(fields, AtspiAccessible*, 0);
      g_autoptr(AtspiAccessible) owner = PageOf(active, field, deadline);
      if (owner != page) return nullptr;
    }
    return g_steal_pointer(&fields);
  }
  if (g_get_monotonic_time() >= deadline) return nullptr;
  return MatchFocus(collection);
}

// A busy window can miss a short state request even though the entire check
// would fit. Allow the remaining budget for the two window checks only.
bool ActiveBefore(AtspiAccessible* window, gint64 deadline) {
  if (!window) return false;
  const auto remaining =
      static_cast<int>((deadline - g_get_monotonic_time()) / 1000);
  if (remaining <= 0) return false;
  if (remaining <= kLookupMs) return ActiveWindow(window);
  atspi_set_timeout(remaining, remaining);
  const bool active = ActiveWindow(window);
  atspi_set_timeout(kLookupMs, kLookupMs);
  return active;
}

AtspiAccessible* Lookup(AtspiAccessible** window, AtspiAccessible* current,
                        bool* loading, gint64 deadline) {
  if (!ActiveBefore(*window, deadline)) {
    if (!loading) return nullptr;
    g_clear_object(window);
    *window = FindWindow(deadline);
  }
  auto* active = *window;
  if (!active || g_get_monotonic_time() >= deadline) return nullptr;
  g_autoptr(GArray) matches = WindowMatches(active, current, deadline);
  if (!matches) return nullptr;
  if (matches->len > 2 || !ActiveBefore(active, deadline))
    return nullptr;
  if (!matches->len) {
    if (loading) *loading = RequestBrowserFields(active);
    return nullptr;
  }
  for (guint i = 0; i < matches->len; ++i) {
    auto* match = g_array_index(matches, AtspiAccessible*, i);
    if (!match || ATSPI_OBJECT(match)->app != ATSPI_OBJECT(active)->app)
      return nullptr;
  }
  auto* focus = g_array_index(matches, AtspiAccessible*, 0);
  if (matches->len == 2) {
    focus = BrowserFocus(active, focus,
                         g_array_index(matches, AtspiAccessible*, 1));
  }
  if (!focus || g_get_monotonic_time() >= deadline) return nullptr;
  return static_cast<AtspiAccessible*>(g_object_ref(focus));
}

AtspiAccessible* Query(AtspiAccessible** window, AtspiAccessible* current,
                       bool* loading, int budget_ms) {
  const auto deadline = g_get_monotonic_time() + budget_ms * 1000;
  atspi_set_timeout(kLookupMs, kLookupMs);
  auto* focus = Lookup(window, current, loading, deadline);
  SetTimeouts();
  return focus;
}
}  // namespace

void SetTimeouts() { atspi_set_timeout(300, 800); }

AtspiAccessible* FindFocus(AtspiAccessible** window, AtspiAccessible* current,
                           bool* loading) {
  if (loading) *loading = false;
  return Query(window, current, loading, kLookupMs);
}

bool ConfirmsFocus(AtspiAccessible* window, AtspiAccessible* target) {
  g_autoptr(AtspiAccessible) original = nullptr;
  g_set_object(&original, window);
  g_autoptr(AtspiAccessible) current =
      Query(&original, target, nullptr, kConfirmMs);
  return current && current == target;
}
}  // namespace field
