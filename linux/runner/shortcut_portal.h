#pragma once

#include <map>

#include "shortcuts.h"

// Request callbacks can outlive the window. Only their weak references cross
// an async boundary. Keep the existing session until a new grant succeeds.
class Portal : public std::enable_shared_from_this<Portal> {
 public:
  Portal(HotkeyHandler handler, ShortcutsChanged changed);
  ~Portal();
  void Bind(FlMethodCall* call);
  void Configure(FlMethodCall* call);
  std::string TakeActivation();

 private:
  enum class Step { kCreate, kList, kBind, kVerify };
  using Names = std::map<std::string, std::string>;
  void Request(Step step);
  void Result(guint32 status, GVariant* results);
  void CheckAssignments(const Names& names);
  void ConnectRegistered(const char* address);
  void Connected();
  void Disconnect();
  void QueryVersion();
  void Signal(const char* type, GVariant* args);
  void Activate(const char* id, GVariant* options);
  void Close(std::string& path);
  void Fail();
  void Finish(const Names& names);
  void ClearRequest();
  void CancelTimer();
  FlValue* Labels(const Names& names);
  static Names Descriptions(GVariant* array);

  HotkeyHandler handler_;
  ShortcutsChanged changed_;
  GDBusConnection* bus_ = nullptr;
  guint response_ = 0;
  guint events_ = 0;
  guint session_events_ = 0;
  guint timeout_ = 0;
  guint version_ = 0;
  guint64 down_ = 0;
  std::string activation_;
  guint64 serial_ = 0;
  std::map<std::string, gint64> held_;
  gint64 repeat_window_ = G_MAXINT64;
  Names active_;
  Names requested_;
  Names announced_;
  Names descriptions_;
  std::string session_;
  std::string candidate_;
  std::string request_;
  Step step_ = Step::kCreate;
  FlMethodCall* pending_ = nullptr;
};
