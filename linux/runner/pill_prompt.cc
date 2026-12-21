#include "pill_prompt.h"

#include <utility>

#include "channel_values.h"
#include "pill_position.h"

void PillPrompt::Build(GtkWidget* surface,
                       std::function<void(const char*)> action) {
  action_ = std::move(action);
  panel_ = gtk_revealer_new();
  gtk_revealer_set_transition_type(GTK_REVEALER(panel_),
                                   GTK_REVEALER_TRANSITION_TYPE_SLIDE_UP);
  gtk_box_pack_start(GTK_BOX(surface), panel_, FALSE, FALSE, 0);
  content_ = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
  gtk_widget_set_name(content_, "grant");
  gtk_container_add(GTK_CONTAINER(panel_), content_);
  atk_object_set_role(gtk_widget_get_accessible(content_), ATK_ROLE_ALERT);
  title_ = gtk_label_new(nullptr);
  help_ = gtk_label_new(nullptr);
  gtk_widget_set_name(help_, "description");
  for (auto* label : {title_, help_}) {
    gtk_label_set_line_wrap(GTK_LABEL(label), TRUE);
    gtk_label_set_max_width_chars(GTK_LABEL(label), 40);
    gtk_label_set_xalign(GTK_LABEL(label), 0);
    gtk_box_pack_start(GTK_BOX(content_), label, FALSE, FALSE, 0);
  }
  auto* row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
  gtk_box_set_homogeneous(GTK_BOX(row), TRUE);
  gtk_box_pack_start(GTK_BOX(content_), row, FALSE, FALSE, 0);
  cancel_ = Button(row);
  accept_ = Button(row);
  gtk_widget_set_name(accept_, "allow");
  atk_object_add_relationship(gtk_widget_get_accessible(accept_),
                              ATK_RELATION_DESCRIBED_BY,
                              gtk_widget_get_accessible(help_));
}

GtkWidget* PillPrompt::Button(GtkWidget* row) {
  auto* button = gtk_button_new();
  PillPosition::TrackButton(button);
  gtk_box_pack_start(GTK_BOX(row), button, TRUE, TRUE, 0);
  g_signal_connect(button, "clicked",
                   G_CALLBACK(+[](GtkButton* sender, gpointer data) {
                     static_cast<PillPrompt*>(data)->Click(sender);
                   }), this);
  return button;
}

void PillPrompt::Click(GtkButton* button) {
  if (!gtk_widget_is_sensitive(content_) || !open()) return;
  const bool accept = GTK_WIDGET(button) == accept_;
  if (replacing_) return action_(accept ? "replaceOnce" : "replaceCancel");
  action_(accept ? "pasteAllow" : "pasteDismiss");
}

void PillPrompt::Configure(FlValue* style) {
  const char* title = Label(style, replacing_ ? "replaceTitle" : "grantTitle");
  atk_object_set_name(gtk_widget_get_accessible(content_), title);
  gtk_label_set_text(GTK_LABEL(title_), title);
  gtk_label_set_text(GTK_LABEL(help_),
                     Label(style, replacing_ ? "replaceHelp" : "grantHelp"));
  gtk_button_set_label(GTK_BUTTON(cancel_), Label(style, "grantCancel"));
  gtk_button_set_label(GTK_BUTTON(accept_),
                       Label(style, replacing_ ? "replaceAccept" : "grantAccept"));
  gtk_widget_set_margin_bottom(content_, replacing_ ? 14 : 4);
}

void PillPrompt::Show(bool grant, bool animate) {
  const bool open = grant || replacing_;
  gtk_widget_set_sensitive(content_, open);
  auto* panel = GTK_REVEALER(panel_);
  gtk_revealer_set_transition_duration(panel, animate ? 160 : 0);
  gtk_revealer_set_reveal_child(panel, open);
}

bool PillPrompt::Replace(bool show, FlValue* style) {
  if (show && (!*Label(style, "replaceTitle") || !*Label(style, "replaceHelp") ||
               !*Label(style, "replaceAccept") || !*Label(style, "grantCancel")))
    return false;
  replacing_ = show;
  Configure(style);
  Show(false, false);
  return true;
}
