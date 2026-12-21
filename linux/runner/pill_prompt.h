#pragma once

#include <flutter_linux/flutter_linux.h>

#include <functional>

// Both questions stay on the non-activating surface. Moving focus to a
// dialog would invalidate the very field the user is trying to paste into.
class PillPrompt {
 public:
  void Build(GtkWidget* surface, std::function<void(const char*)> action);
  void Configure(FlValue* style);
  void Show(bool grant, bool animate);
  bool Replace(int seconds, bool can_extend, FlValue* style);
  bool replacing() const { return replacing_; }
  bool open() const { return gtk_revealer_get_reveal_child(GTK_REVEALER(panel_)); }
  GtkWidget* content() const { return content_; }

 private:
  GtkWidget* Button(GtkWidget* row);
  void Click(GtkButton* button);

  std::function<void(const char*)> action_;
  GtkWidget* panel_ = nullptr;
  GtkWidget* content_ = nullptr;
  GtkWidget* title_ = nullptr;
  GtkWidget* help_ = nullptr;
  GtkWidget* cancel_ = nullptr;
  GtkWidget* accept_ = nullptr;
  GtkWidget* timing_ = nullptr;
  GtkWidget* countdown_ = nullptr;
  GtkWidget* extend_ = nullptr;
  bool replacing_ = false;
};
