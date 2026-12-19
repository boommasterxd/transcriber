#pragma once

#include <windows.h>

#include <array>
#include <memory>

#include "channel_values.h"
#include "pill_preview.h"

struct PillFrame {
  bool active = false;
  bool waiting = false;
  bool dismissible = false;
  bool pending = false;
  bool pause = false;
  bool paused = false;
  bool processing = false;
  bool caption = false;
  double level = 0;
  int seconds = 0;
  std::wstring preview;
  std::wstring progress;
  int width = 216;
  int height = pill_layout::kBar;
  int reserved = pill_layout::kBar;
};

enum class PillButton : int { kDiscard = 1, kPause, kMain };

struct PillFonts;

class PillPainter {
 public:
  PillPainter();
  ~PillPainter();
  std::unique_ptr<PillFonts> fonts;
  Map style;
  PillFrame frame;
  PillPreview<std::wstring> preview;
  bool preview_rtl = false;
  PillMotion motion;
  PillReveal reveal;
  PillExpansion controls;
  PillExpansion playback;
  std::array<PillExpansion, 3> hover{};
  bool reduced = false;
  double scale = 1;
  double text_scale = 1;
  float line_width = 1.f;

  bool Available() const { return token_ != 0; }
  double ButtonOpacity(PillButton button) const {
    return button == PillButton::kPause ? reveal.details * controls.Amount()
                                        : reveal.controls;
  }
  int Pixels(int value) const;
  void PreparePreview(bool visible, double now, bool instant);
  void Background(HWND window);
  void Button(const DRAWITEMSTRUCT& item);

 private:
  ULONG_PTR token_ = 0;
};
