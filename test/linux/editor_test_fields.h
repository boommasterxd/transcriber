#pragma once

#include <gtk/gtk.h>

// These accessibility providers run only in the isolated GTK target process.
namespace test_fields {
struct Fields {
  GtkWidget* entry = gtk_entry_new();
  GtkWidget* other = gtk_entry_new();
  GtkWidget* button = gtk_button_new();
};

// Simulate Chromium keeping the page focused while the native toolbar takes
// input, without sending a focus change to the listener.
namespace browser {
inline AtkObject* address = nullptr;
inline bool in_toolbar = false;
inline decltype(AtkObjectClass::get_attributes) attributes;
inline decltype(AtkObjectClass::ref_state_set) states;

inline AtkAttributeSet* Attributes(AtkObject* object) {
  auto* all = attributes ? attributes(object) : nullptr;
  auto* name = g_new0(AtkAttribute, 1);
  name->name = g_strdup(object == address ? "class" : "tag");
  name->value = g_strdup(object == address ? "OmniboxViewViews" : "div");
  return g_slist_prepend(all, name);
}

inline AtkStateSet* States(AtkObject* object) {
  auto* result = states(object);
  if (object != address) atk_state_set_add_state(result, ATK_STATE_SELECTABLE_TEXT);
  if (in_toolbar && object == address)
    atk_state_set_add_state(result, ATK_STATE_FOCUSED);
  return result;
}

inline void Add(GtkWidget* root, GtkWidget* field, AtkRole role) {
  auto* group = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
  gtk_container_add(GTK_CONTAINER(root), group);
  atk_object_set_role(gtk_widget_get_accessible(group), role);
  gtk_container_add(GTK_CONTAINER(group), field);
}

inline void Install(GtkWidget* box, const Fields& fields, bool gecko) {
  Add(box, fields.other, ATK_ROLE_TOOL_BAR);
  // A web comment dialog has no ACTIVE state of its own. Its field must
  // remain usable, but must lose to the real address bar on dual focus.
  auto* dialog = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
  Add(box, dialog, ATK_ROLE_DOCUMENT_WEB);
  atk_object_set_role(gtk_widget_get_accessible(dialog), ATK_ROLE_DIALOG);
  gtk_container_add(GTK_CONTAINER(dialog), fields.entry);
  // Both browsers expose a contenteditable div as a selectable section.
  atk_object_set_role(gtk_widget_get_accessible(fields.entry), ATK_ROLE_SECTION);
  gtk_entry_set_text(GTK_ENTRY(fields.other), "url");
  auto* util = ATK_UTIL_CLASS(g_type_class_ref(ATK_TYPE_UTIL));
  if (gecko) {
    util->get_toolkit_name = [] { return "Gecko"; };
    // Give the entry a real accessible child to simulate paragraph offsets.
    gtk_entry_set_icon_from_icon_name(GTK_ENTRY(fields.entry),
                                      GTK_ENTRY_ICON_SECONDARY, "edit-clear");
  } else {
    util->get_toolkit_name = [] { return "Chromium"; };
  }
  g_type_class_unref(util);
  address = gtk_widget_get_accessible(fields.other);
  atk_object_set_role(address, ATK_ROLE_ENTRY);
  auto* klass = ATK_OBJECT_GET_CLASS(address);
  attributes = klass->get_attributes;
  states = klass->ref_state_set;
  klass->get_attributes = Attributes;
  klass->ref_state_set = States;
}
}  // namespace browser

// GTK 4 search boxes have ENTRY and SENSITIVE without ENABLED. Simulate
// the bridge on our existing GTK 3 fixture so CI needs no second toolkit.
namespace search {
inline decltype(AtkObjectClass::ref_state_set) states;
inline AtkStateSet* States(AtkObject* object) {
  auto* result = states(object);
  atk_state_set_remove_state(result, ATK_STATE_ENABLED);
  return result;
}

inline void Install(const Fields& fields) {
  auto* util = ATK_UTIL_CLASS(g_type_class_ref(ATK_TYPE_UTIL));
  util->get_toolkit_name = [] { return "GTK"; };
  g_type_class_unref(util);
  auto* entry = gtk_widget_get_accessible(fields.entry);
  atk_object_set_role(entry, ATK_ROLE_ENTRY);
  atk_object_set_role(gtk_widget_get_accessible(fields.other), ATK_ROLE_TEXT);
  auto* klass = ATK_OBJECT_GET_CLASS(entry);
  states = klass->ref_state_set;
  klass->ref_state_set = States;
}
}  // namespace search

// Qt 6 can publish both the multi-line editor and its non-interactive
// viewport as focused. A focusable child is a different control.
namespace qt {
inline bool interactive = false;
inline decltype(AtkObjectClass::ref_state_set) entry_states;
inline decltype(AtkObjectClass::ref_state_set) child_states;

inline AtkStateSet* EntryStates(AtkObject* object) {
  auto* result = entry_states(object);
  atk_state_set_remove_state(result, ATK_STATE_SINGLE_LINE);
  atk_state_set_add_state(result, ATK_STATE_MULTI_LINE);
  return result;
}

inline AtkStateSet* ChildStates(AtkObject* object) {
  auto* result = child_states(object);
  atk_state_set_add_state(result, ATK_STATE_FOCUSED);
  if (interactive) atk_state_set_add_state(result, ATK_STATE_FOCUSABLE);
  return result;
}

inline void Install(const Fields& fields, bool focusable) {
  interactive = focusable;
  auto* util = ATK_UTIL_CLASS(g_type_class_ref(ATK_TYPE_UTIL));
  util->get_toolkit_name = [] { return "Qt"; };
  g_type_class_unref(util);
  gtk_entry_set_icon_from_icon_name(GTK_ENTRY(fields.entry),
                                    GTK_ENTRY_ICON_SECONDARY, "edit-clear");
  auto* entry = gtk_widget_get_accessible(fields.entry);
  atk_object_set_role(entry, ATK_ROLE_TEXT);
  auto* child = atk_object_ref_accessible_child(entry, 0);
  g_assert_nonnull(child);
  atk_object_set_role(child, ATK_ROLE_FILLER);
  auto* parent_class = ATK_OBJECT_GET_CLASS(entry);
  entry_states = parent_class->ref_state_set;
  parent_class->ref_state_set = EntryStates;
  auto* child_class = ATK_OBJECT_GET_CLASS(child);
  child_states = child_class->ref_state_set;
  child_class->ref_state_set = ChildStates;
  g_object_unref(child);
}
}  // namespace qt
}  // namespace test_fields
