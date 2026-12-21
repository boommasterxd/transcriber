#pragma once

#include <gtk/gtk.h>

#include <memory>

#include "tray_menu.h"

// A watcher can run even when there is no panel to display its items.
// Only let the main window hide after both panel and registration are ready.
class TrayIcon : public std::enable_shared_from_this<TrayIcon> {
 public:
  TrayIcon(GtkWindow* window, TrayMenu::Handler handler);
  ~TrayIcon();
  TrayIcon(const TrayIcon&) = delete;
  TrayIcon& operator=(const TrayIcon&) = delete;

  void Start(bool login);
  void Label(const char* open, const char* quit, const char* running);
  void RefreshIcon();
  void Background();
  void Withdraw();
  bool Available() const { return registered_ && hosted_; }
  std::string TakeActivation();

 private:
  void Connect(GDBusConnection* bus);
  void Watch(GDBusProxy* proxy);
  void Register();
  void Host(bool present);
  bool Export();
  void Activate(const char* method, GVariant* args);
  void Notification(const char* signal, GVariant* args);
  GVariant* Property(const char* name) const;

  GtkWindow* window_;
  TrayMenu menu_;
  GVariant* pixmaps_ = nullptr;
  GDBusConnection* bus_ = nullptr;
  GDBusProxy* watcher_ = nullptr;
  guint object_ = 0;
  guint generation_ = 0;
  guint subscription_ = 0;
  guint notice_ = 0;
  guint revision_ = 0;
  std::string open_label_;
  std::string quit_label_;
  std::string running_;
  bool registered_ = false;
  bool hosted_ = false;
  bool announce_ = false;
  std::string activation_;
  gint64 activation_time_ = 0;
};
