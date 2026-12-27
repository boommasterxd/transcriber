#pragma once

#include <flutter_linux/flutter_linux.h>

#include <vector>

#include "editor.h"
#include "overlay.h"
#include "pcm_input.h"
#include "pill_click.h"
#include "shortcut_capture.h"
#include "shortcuts.h"
#include "tray_icon.h"
#include "wayland_paste.h"
#include "window_frame.h"

class IdleInhibitor;

class DesktopHost {
 public:
  DesktopHost(GtkWindow* window, FlEngine* engine, bool login);
  ~DesktopHost();
  void Open(const char* path);
  bool HandleClose();

 private:
  void Call(FlMethodCall* call);
  bool CallService(FlMethodCall* call, const std::string& method,
                   FlValue* args);
  void ConfigureTray(FlValue* args);
  void Activate(const std::string& action, gint64 elapsed = 0);
  void DispatchFieldAction(const std::string& action, gint64 elapsed);
  void DictationShortcut(const std::string& action);
  void Send(const char* method, FlValue* value = nullptr);
  void Ready(FlMethodCall* call);
  void Access(FlMethodCall* call, FlValue* args);
  void Prepare(FlMethodCall* call, const std::string& original);
  bool WaitingForClipboard() const;
  bool WaitingToPrepare() const;
  void Prepared(FlMethodCall* call);
  void Commit(FlMethodCall* call, FlValue* args);
  void AccessLost();
  void PresentMain();
  void Configure(FlValue* args);
  void Present(FlValue* args);
  void End(const std::string& id);
  void Quit(FlMethodCall* call, const std::string& method);
  void Bind(FlMethodCall* call, FlValue* args);
  void RequestField(const std::string& action, bool can_wait);
  void SendField(const std::string& action, const std::string& id, bool starting);
  bool DeferFieldRequest(const std::string& action);
  const char* PasteProblem() const;

  GtkWindow* window_;
  WindowFrame frame_;
  FlMethodChannel* channel_;
  bool login_;
  bool background_ = false;
  ShortcutCapture capture_;
  PillClick pill_click_;
  bool restoring_ = false;
  bool quitting_ = false;
  bool recording_ = false;
  bool ready_ = false;
  bool setup_ = false;
  bool shortcuts_ = false;
  bool automatic_ = false;
  bool visible_ = false;
  bool dictating_ = false;
  std::shared_ptr<IdleInhibitor> idle_inhibitor_;
  bool waiting_ = false;
  bool clipboard_ = false;
  std::string prepared_id_;
  gint64 prepared_at_ = 0;
  FlMethodCall* pending_prepare_ = nullptr;
  guint prepare_wait_ = 0;
  gint64 deferred_release_ = -1;
  gulong activated_ = 0;
  std::vector<std::string> files_;
  Editor editor_;
  std::shared_ptr<paste::WaylandPaste> paste_;
  PcmInput microphone_;
  Overlay overlay_;
  Shortcuts keys_;
  std::shared_ptr<TrayIcon> tray_;
};
