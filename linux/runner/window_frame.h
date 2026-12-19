#pragma once

#include <flutter_linux/flutter_linux.h>

// GTK keeps resize grips and window-manager integration. Flutter paints and
// hit-tests the actions in the toolbar of the current page.
class WindowFrame {
 public:
  WindowFrame(GtkWindow* window, FlEngine* engine);
  ~WindowFrame();
  WindowFrame(const WindowFrame&) = delete;
  WindowFrame& operator=(const WindowFrame&) = delete;
  void EndHover();

 private:
  void Call(FlMethodCall* call);
  void Changed(GdkWindowState flags);
  void SyncCorners();
  void RememberPress();
  void SetBorder(FlValue* arguments);
  void Drag();

  GtkWindow* window_;
  FlMethodChannel* channel_;
  GtkGesture* buttons_;
  GtkCssProvider* border_ = gtk_css_provider_new();
  GdkEvent* press_ = nullptr;
  gulong state_handler_;
  gulong motion_handler_;
};
