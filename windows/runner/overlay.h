#pragma once

#include <windows.h>

#include <functional>

#include "pill_accessibility.h"
#include "pill_painter.h"

class Overlay {
 public:
  using Action = std::function<void(const std::string&)>;
  explicit Overlay(Action action);
  ~Overlay();
  bool Available();
  void Configure(const Map& values);
  bool Present(const Map& values);
  void Reset();
  void Follow(HMONITOR monitor);

 private:
  static LRESULT CALLBACK Procedure(HWND window, UINT message, WPARAM wparam,
                                    LPARAM lparam);
  LRESULT Handle(UINT message, WPARAM wparam, LPARAM lparam);
  LRESULT HandleControl(UINT message, WPARAM wparam, LPARAM lparam);
  void CreateButtons();
  void Layout(bool align);
  POINT Origin(const RECT& area, SIZE extent) const;
  void Animate();
  void Tick();
  void Drag(UINT message, LPARAM lparam);
  void Describe(const std::wstring& status);
  void ReadPreview(const Map& values, bool align, double now,
                   const std::wstring& status);
  void Transition(bool visible);
  void ApplyVisibility();
  void ClipSurface();
  void UpdateButton(PillButton button, bool visible, int left,
                    const char* text);
  void Move(LPARAM point);
  void Invoke(PillButton id);

  PillAccessibility accessibility_;
  PillPainter painter_;
  PillVisibility visibility_;
  Action action_;
  HWND window_ = nullptr;
  HMONITOR monitor_ = nullptr;
  HMONITOR field_monitor_ = nullptr;
  bool showing_ = false;
  bool dragging_ = false;
  bool ticking_ = false;
  POINT drag_{};
  POINT offset_{};
  SIZE pixels_{};
  RECT clip_{};
};
