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
  timing_ = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
  gtk_widget_set_no_show_all(timing_, TRUE);
  gtk_box_pack_start(GTK_BOX(content_), timing_, FALSE, FALSE, 0);
  countdown_ = gtk_label_new(nullptr);
  gtk_label_set_line_wrap(GTK_LABEL(countdown_), TRUE);
  gtk_label_set_max_width_chars(GTK_LABEL(countdown_), 40);
  gtk_label_set_xalign(GTK_LABEL(countdown_), 0);
  gtk_box_pack_start(GTK_BOX(timing_), countdown_, FALSE, FALSE, 0);
  extend_ = Button(timing_);
  gtk_widget_show(countdown_);
  gtk_widget_show(extend_);
  atk_object_add_relationship(gtk_widget_get_accessible(extend_),
                              ATK_RELATION_DESCRIBED_BY,
                              gtk_widget_get_accessible(countdown_));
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
  if (GTK_WIDGET(button) == extend_) {
    if (replacing_ && gtk_widget_get_sensitive(extend_)) action_("replaceExtend");
    return;
  }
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
  gtk_button_set_label(GTK_BUTTON(extend_), Label(style, "replaceExtend"));
  gtk_widget_set_margin_bottom(content_, replacing_ ? 14 : 4);
}

void PillPrompt::Show(bool grant, bool animate) {
  const bool open = grant || replacing_;
  gtk_widget_set_sensitive(content_, open);
  auto* panel = GTK_REVEALER(panel_);
  gtk_revealer_set_transition_duration(panel, animate ? 160 : 0);
  gtk_revealer_set_reveal_child(panel, open);
}

bool PillPrompt::Replace(int seconds, bool can_extend, FlValue* style) {
  const bool show = seconds > 0;
  const auto* remaining = Label(style, "replaceTimeRemaining");
  if (show && (!*Label(style, "replaceTitle") || !*Label(style, "replaceHelp") ||
               !*Label(style, "replaceAccept") || !*Label(style, "grantCancel") ||
               !*remaining || !*Label(style, "replaceExtend")))
    return false;
  if (show) {
    g_autofree char* text =
        g_strdup_printf("%s %02d:%02d", remaining, seconds / 60, seconds % 60);
    if (!g_str_equal(gtk_label_get_text(GTK_LABEL(countdown_)), text))
      gtk_label_set_text(GTK_LABEL(countdown_), text);
    gtk_widget_set_sensitive(extend_, can_extend);
  }
  if (replacing_ == show) return true;
  replacing_ = show;
  auto* alert = gtk_widget_get_accessible(content_);
  auto* timer = gtk_widget_get_accessible(countdown_);
  if (show)
    atk_object_add_relationship(alert, ATK_RELATION_DESCRIBED_BY, timer);
  else
    atk_object_remove_relationship(alert, ATK_RELATION_DESCRIBED_BY, timer);
  gtk_widget_set_visible(timing_, show);
  Configure(style);
  Show(false, false);
  return true;
}
