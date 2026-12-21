#pragma once

#include <gio/gio.h>

#include <functional>
#include <string>

// Only two fixed actions cross the session bus. No window titles, clipboard
// data, file names or recording state are part of the menu.
class TrayMenu {
 public:
  enum class Action { kOpen, kQuit };
  using Handler = std::function<void(Action)>;

  explicit TrayMenu(Handler handler);
  ~TrayMenu();
  TrayMenu(const TrayMenu&) = delete;
  TrayMenu& operator=(const TrayMenu&) = delete;
  bool Export(GDBusConnection* bus);
  void Label(const char* open, const char* quit);
  void Open() const { handler_(Action::kOpen); }
  void Quit() const { handler_(Action::kQuit); }

 private:
  GVariant* Properties(int id) const;
  GVariant* Layout(int id, int depth) const;
  GVariant* Group(GVariant* args) const;
  void Call(const char* method, GVariant* args, GDBusMethodInvocation* reply);

  Handler handler_;
  GDBusConnection* bus_ = nullptr;
  guint object_ = 0;
  std::string open_;
  std::string quit_;
  guint revision_ = 0;
};
