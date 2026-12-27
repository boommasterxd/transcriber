#include "desktop_host.h"

#include <gdk/gdkwayland.h>

#include "channel_values.h"
#include "desktop_entry.h"
#include "editor_discovery.h"
#include "file_dialog.h"
#include "idle_inhibitor.h"
#include "login_start.h"

DesktopHost::DesktopHost(GtkWindow* window, FlEngine* engine, bool login)
    : window_(window),
      frame_(window, engine),
      login_(login),
      editor_({}, [this](bool focused) {
        Send(focused ? "fieldEntered" : "fieldLeft");
      }),
      overlay_([this](const char* command) { Activate(command); }),
      keys_(
          [this](const std::string& key, gint64 time) {
            if (!capture_.Captures(key, gtk_window_is_active(window_)))
              return Activate(key, time);
            if (key == "release") return;
            g_autoptr(FlValue) action = fl_value_new_string(key.c_str());
            Send("capturedShortcut", action);
          },
          [this](FlValue* labels) { Send("bindingsChanged", labels); }) {
  editor_.OnLocation([this](auto point) { overlay_.Follow(point); });
  if (GDK_IS_WAYLAND_DISPLAY(gdk_display_get_default())) {
    paste_ = std::make_shared<paste::WaylandPaste>(
        [this] { AccessLost(); }, [this](const std::string& token) {
          g_autoptr(FlValue) value = fl_value_new_string(token.c_str());
          Send("pasteRenewed", value);
        },
        [this](int seconds, bool can_extend) {
          return overlay_.ReplaceClipboard(seconds, can_extend);
        });
  }
  activated_ = g_signal_connect(
      window_, "notify::is-active",
      G_CALLBACK(+[](GtkWindow* window, GParamSpec*, gpointer data) {
        if (!gtk_window_is_active(window)) return;
        auto* self = static_cast<DesktopHost*>(data);
        gtk_window_set_urgency_hint(window, FALSE);
        if (self->tray_) self->tray_->Withdraw();
        if (self->restoring_) {
          self->restoring_ = false;
          self->frame_.EndHover();
        }
        self->login_ = false;
        if (self->paste_) self->paste_->Inspect(window);
      }),
      this);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  channel_ = fl_method_channel_new(fl_engine_get_binary_messenger(engine),
                                   "app/desktop", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      channel_,
      [](FlMethodChannel*, FlMethodCall* call, gpointer data) {
        static_cast<DesktopHost*>(data)->Call(call);
      },
      this, nullptr);
}

DesktopHost::~DesktopHost() {
  ready_ = false;
  if (activated_) g_signal_handler_disconnect(window_, activated_);
  if (paste_) paste_->Close();
  fl_method_channel_set_method_call_handler(channel_, nullptr, nullptr,
                                            nullptr);
  g_clear_object(&channel_);
}

bool DesktopHost::HandleClose() {
  if (!ready_ || quitting_) return false;
  if (!background_) {
    // The gate checks for unsaved work before allowing a second close.
    Send("requestQuit");
    return true;
  }
  // Keep recordings and sessions without a tray reachable in the switcher.
  // Hiding only the toplevel leaves the engine, file handler and shortcuts
  // alive. Flutter reconnects its subsurface when GTK remaps the window.
  if (recording_ || !tray_ || !tray_->Available()) {
    gtk_window_iconify(window_);
    if (tray_ && !tray_->Available()) tray_->Background();
  } else {
    restoring_ =
        GDK_IS_WAYLAND_DISPLAY(gtk_widget_get_display(GTK_WIDGET(window_)));
    gtk_widget_hide(GTK_WIDGET(window_));
  }
  return true;
}

void DesktopHost::Send(const char* method, FlValue* value) {
  if (ready_) {
    fl_method_channel_invoke_method(channel_, method, value, nullptr, nullptr,
                                    nullptr);
  }
}

void DesktopHost::Open(const char* path) {
  if (!ready_) {
    if (files_.size() < 8) files_.emplace_back(path);
    return;
  }
  g_autoptr(FlValue) value = fl_value_new_string(path);
  Send("openAudio", value);
}

void DesktopHost::Ready(FlMethodCall* call) {
  ready_ = true;
  auto* args = fl_method_call_get_args(call);
  setup_ = Flag(args, "setup");
  if (setup_) login_start::FinishDiscovery();
  // Keep a background launch reachable even if a portal or setup is pending.
  if (login_) ConfigureTray(args);
  // Identify the fully initialized main window for window managers. The
  // recording overlay and temporary startup view never have this role.
  gtk_window_set_role(window_, "transcriber-main");
  g_autoptr(FlValue) values = fl_value_new_list();
  for (const auto& file : files_) {
    fl_value_append_take(values, fl_value_new_string(file.c_str()));
  }
  files_.clear();
  Success(call, values);
}

void DesktopHost::PresentMain() {
  const auto tray_token = tray_ ? tray_->TakeActivation() : std::string();
  const auto shortcut = keys_.TakeActivation();
  const auto& token = tray_token.empty() ? shortcut : tray_token;
  if (paste_ && !token.empty())
    gdk_wayland_display_set_startup_notification_id(gdk_display_get_default(),
                                                    token.c_str());
  gtk_window_set_focus_on_map(window_, TRUE);
  gtk_window_deiconify(window_);
  gtk_window_present(window_);
  if (token.empty() && !gtk_window_is_active(window_))
    gtk_window_set_urgency_hint(window_, TRUE);
}

const char* DesktopHost::PasteProblem() const {
  if (!editor_.NeedsPaste()) return nullptr;
  if (!clipboard_) return "pasteDisabled";
  return paste_ ? paste_->Unavailable() : nullptr;
}

bool DesktopHost::DeferFieldRequest(const std::string& action) {
  deferred_release_ = -1;
  return editor_.WaitForFocus([this, action] {
    if (!ready_ || quitting_) return;
    RequestField(action, false);
    if (action == "press" && deferred_release_ >= 0)
      Activate("release", deferred_release_);
  });
}

void DesktopHost::RequestField(const std::string& action, bool can_wait) {
  if (!overlay_.Available()) return Send("overlayUnavailable");
  const bool show = action == "show";
  if (gtk_window_is_active(window_)) {
    g_autoptr(FlValue) local = fl_value_new_string("app");
    return Send(action.c_str(), local);
  }
  // The accessibility bus may have been unavailable during login.
  if (can_wait && (shortcuts_ || automatic_ || visible_)) editor_.Listen(true);
  const auto starting = !editor_.Active();
  const std::string id = show ? std::string() : editor_.Begin();
  if (show && editor_.CanStart()) return Send("show");
  if (id.empty() && can_wait && DeferFieldRequest(action)) return;
  SendField(action, id, starting);
}

void DesktopHost::SendField(const std::string& action, const std::string& id,
                            bool starting) {
  const bool show = action == "show";
  if (!show && id.empty() && editor_.Selected()) return Send("selectionActive");
  if (action == "press" && id.empty()) {
    if (editor_.BlockedField()) return Send("noField");
    g_autoptr(FlValue) unbound = fl_value_new_string("");
    return Send("press", unbound);
  }
  if (id.empty() && editor_.MissingAccessibility()) return Send("editorHidden");
  if (show) return Send("noField");
  const auto* problem = starting ? PasteProblem() : nullptr;
  if (problem) {
    editor_.End(id);
    return Send(problem);
  }
  g_autoptr(FlValue) result = fl_value_new_string(id.c_str());
  Send(action.c_str(), result);
}

void DesktopHost::DictationShortcut(const std::string& action) {
  if (dictating_ || (waiting_ && action == "shortcutDiscard"))
    Send(action.c_str());
}

void DesktopHost::Activate(const std::string& action, gint64 elapsed) {
  if (!ready_ || setup_ || quitting_) return;
  if (action == "replaceOnce" || action == "replaceCancel") {
    if (paste_) paste_->Decide(action == "replaceOnce");
    return;
  }
  if (paste_ && paste_->Asking()) {
    if (action == "shortcutDiscard") paste_->Decide(false);
    if (action == "replaceExtend") paste_->Extend();
    return;
  }
  if (action == "replaceExtend") return;
  if (action == "shortcutPause" || action == "shortcutDiscard")
    return DictationShortcut(action);
  if (action == "pasteAllow" || action == "pasteDismiss")
    return Send(action.c_str());
  DispatchFieldAction(action, elapsed);
}

void DesktopHost::DispatchFieldAction(const std::string& action, gint64 elapsed) {
  if (action == "click") {
    gint interval = 0;
    g_object_get(gtk_widget_get_settings(GTK_WIDGET(window_)),
                 "gtk-double-click-time", &interval, nullptr);
    if (!pill_click_.Accept(!dictating_ && !waiting_,
                            std::chrono::milliseconds(interval))) return;
  }
  if (action == "press" || action == "click") {
    if (dictating_) return Send("finish");
    if (waiting_) return Send("insert");
  }
  if (editor_.Waiting()) {
    // Keep a quick tap in order while the browser exposes its first field.
    if (action == "release") {
      deferred_release_ = elapsed;
      return;
    }
    editor_.CancelWait();
  }
  if (action == "press" || action == "click" ||
      (action == "show" && !visible_)) {
    RequestField(action, true);
  } else if (action == "release") {
    g_autoptr(FlValue) value = fl_value_new_int(elapsed);
    Send("release", value);
  } else {
    Send(action.c_str());
  }
}

void DesktopHost::AccessLost() {
  if (editor_.NeedsPaste()) editor_.Revoke();
  if (paste_) Send("pasteClosed");
}

void DesktopHost::Access(FlMethodCall* call, FlValue* args) {
  if (!paste_) return Success(call);
  if (Flag(args, "pill") && clipboard_ && !setup_ && !quitting_)
    return paste_->Request(nullptr, call);
  if (args && fl_value_get_type(args) == FL_VALUE_TYPE_STRING)
    paste_->Remember(StringValue(args));
  if (args && fl_value_get_type(args) == FL_VALUE_TYPE_BOOL) {
    if (fl_value_get_bool(args) && clipboard_) {
      return paste_->Request(window_, call);
    }
    paste_->Forget();
  }
  g_autoptr(FlValue) result = fl_value_new_bool(paste_->Ready());
  Success(call, result);
}

void DesktopHost::Prepare(FlMethodCall* call, const std::string& original) {
  const auto pressed = g_get_monotonic_time();
  const bool confirm = original.empty();
  std::string id;
  const bool allowed = confirm ? waiting_ : dictating_;
  if (allowed && gtk_window_is_active(window_)) {
    id = "app";
  } else if (allowed) {
    const bool native_origin = original != "app" && original != "unbound";
    id = editor_.Prepare(native_origin ? original : "");
    const char* problem = nullptr;
    if (!id.empty()) problem = PasteProblem();
    if (id.empty() && editor_.Selected()) problem = "selectionActive";
    if (problem) {
      editor_.End(id);
      prepared_id_.clear();
      return Failure(call, problem);
    }
  }
  prepared_id_ = id;
  prepared_at_ = pressed;
  g_autoptr(FlValue) result = fl_value_new_string(id.c_str());
  Success(call, result);
}

void DesktopHost::Commit(FlMethodCall* call, FlValue* args) {
  const std::string id = Label(args, "id");
  const auto* text = Label(args, "text");
  const bool clipboard = clipboard_ && Flag(args, "clipboard");
  const bool portal = paste_ && clipboard;
  const auto done = portal && editor_.NeedsPaste()
                        ? InsertResult::kNotSent
                        : editor_.Commit(id, text, clipboard);
  if (portal && done == InsertResult::kNotSent && editor_.NeedsPaste()) {
    g_object_ref(call);
    const auto since = id == prepared_id_ ? prepared_at_ : g_get_monotonic_time();
    paste_->Paste(
        text, since, editor_.PasteCheck(id, !paste_->Active()),
        [this, id, call](InsertResult done) {
          // A restored grant learns the clipboard formats only at commit.
          const auto* problem = done == InsertResult::kNotSent && paste_->Active()
                                    ? paste_->Unavailable()
                                    : nullptr;
          editor_.End(id);
          g_autoptr(FlValue) result =
              fl_value_new_string(problem ? problem : InsertName(done));
          Success(call, result);
          g_object_unref(call);
        });
    return;
  }
  editor_.End(id);
  g_autoptr(FlValue) result = fl_value_new_string(InsertName(done));
  Success(call, result);
}

void DesktopHost::ConfigureTray(FlValue* args) {
  background_ = !quitting_ && Flag(args, "background");
  if (!background_ && !login_) {
    tray_.reset();
    return;
  }
  if (!tray_) {
    tray_ = std::make_shared<TrayIcon>(window_, [this](TrayMenu::Action action) {
      if (action == TrayMenu::Action::kOpen) {
        PresentMain();
      } else {
        Send("requestQuit");
      }
    });
    tray_->Start(login_);
  }
  tray_->Label(Label(args, "open"), Label(args, "quit"), Label(args, "running"));
}

void DesktopHost::Configure(FlValue* args) {
  setup_ = Flag(args, "setup");
  ConfigureTray(args);
  recording_ = Flag(args, "recording");
  if (clipboard_ && !Flag(args, "clipboard")) {
    if (paste_) paste_->Forget();
    AccessLost();
  }
  clipboard_ = Flag(args, "clipboard");
  shortcuts_ = Flag(args, "shortcutsEnabled");
  automatic_ = Flag(args, "automatic");
  editor_.Listen(shortcuts_ || automatic_ || visible_);
  login_start::FinishDiscovery();
  editor_.Observe(automatic_, visible_);
  overlay_.Configure(args);
}

void DesktopHost::Present(FlValue* args) {
  visible_ = Flag(args, "visible");
  dictating_ = Flag(args, "active");
  waiting_ = Flag(args, "waiting");
  if (Flag(args, "dismissible"))
    editor_.OnNoticeInteraction([this] { Send("dismiss"); });
  else
    editor_.OnNoticeInteraction(nullptr);
  editor_.Listen(shortcuts_ || automatic_ || visible_);
  editor_.Observe(automatic_, visible_);
  overlay_.Present(args);
}

void DesktopHost::Quit(FlMethodCall* call, const std::string& method) {
  if (method != "quit" && !quitting_) {
    auto* app = gtk_window_get_application(window_);
    g_object_set_data(G_OBJECT(app), "restart",
                      GINT_TO_POINTER(method == "restartUpdated" ? 2 : 1));
  }
  Success(call);
  if (quitting_) return;
  quitting_ = true;
  gtk_window_close(window_);
}

void DesktopHost::Bind(FlMethodCall* call, FlValue* args) {
  // Start observing fields before a portal prompt can delay restoration.
  if (!setup_ && Flag(args, "restore") &&
      (*Label(args, "dictate") || *Label(args, "show"))) {
    editor_.Listen(true);
    login_start::FinishDiscovery();
  }
  keys_.Bind(call);
}

bool DesktopHost::CallService(FlMethodCall* call, const std::string& method,
                              FlValue* args) {
  if (method == "autostart") {
    login_start::Handle(call, args);
  } else if (method == "fieldDiscoveryHelp") {
    g_object_ref(call);
    field::DiscoveryHelp([call](const char* status) {
      g_autoptr(FlValue) result = fl_value_new_string(status);
      Success(call, result);
      g_object_unref(call);
    });
  } else if (method == "enableFieldDiscovery") {
    g_object_ref(call);
    field::EnableDiscovery([call](bool enabled) {
      g_autoptr(FlValue) result = fl_value_new_bool(enabled);
      Success(call, result);
      g_object_unref(call);
    });
  } else if (method == "appImageMenu") {
    desktop_entry::CheckAppImageMenu(call);
  } else if (method == "launcherAccent") {
    if (!desktop_entry::SetIcon(window_, StringValue(args)))
      Failure(call, "icon");
    else {
      if (tray_) tray_->RefreshIcon();
      Success(call);
    }
  } else if (method == "microphone") {
    microphone_.Call(call);
  } else if (method == "exportLocation" || method == "importLocation") {
    ChooseFile(window_, call, method == "exportLocation");
  } else if (method == "pasteAccess") {
    Access(call, args);
  } else if (method == "prepare") {
    Prepare(call, StringValue(args));
  } else if (method == "commit") {
    Commit(call, args);
  } else if (method == "shareText" || method == "validate") {
    // No XDG share sheet exists. Ask the Flutter shell to offer copy/save.
    const std::string id = method == "validate" ? StringValue(args) : "";
    const bool valid = method == "validate" &&
        (id == "app" ? gtk_window_is_active(window_) : editor_.Validate(id));
    g_autoptr(FlValue) result = fl_value_new_bool(valid);
    Success(call, result);
  } else {
    return false;
  }
  return true;
}

void DesktopHost::End(const std::string& id) {
  editor_.End(id);
  if (paste_ && !editor_.Active()) paste_->CancelPending();
}

void DesktopHost::Call(FlMethodCall* call) {
  const std::string method = fl_method_call_get_name(call);
  FlValue* args = fl_method_call_get_args(call);
  if (CallService(call, method, args)) return;
  if (method == "ready") return Ready(call);
  if (method == "bind") return Bind(call, args);
  if (method == "configureShortcuts") return keys_.Configure(call);
  if (method == "presentMain") {
    PresentMain();
  } else if (method == "configure") {
    Configure(args);
  } else if (method == "present") {
    Present(args);
  } else if (method == "keepScreenOn") {
    idle_inhibitor_ = Flag(args, "enabled") ? IdleInhibitor::Acquire() : nullptr;
  } else if (method == "captureShortcuts") {
    capture_.SetEditing(args && fl_value_get_type(args) == FL_VALUE_TYPE_BOOL &&
                        fl_value_get_bool(args));
  } else if (method == "copyText") {
    if (!Editor::Copy(StringValue(args))) return Failure(call, "copy");
  } else if (method == "end") {
    End(StringValue(args));
  } else if (method == "resetPill") {
    overlay_.Reset();
  } else if (method == "quit" || method == "restart" || method == "restartUpdated") {
    return Quit(call, method);
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  Success(call);
}
