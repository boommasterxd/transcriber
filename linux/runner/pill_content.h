#pragma once

#include <flutter_linux/flutter_linux.h>

#include <string>

#include "pill_preview.h"

// One bounded text layout and one frame clock for the visible overlay.
// Transient subtitles never participate in the shell's size negotiation.
class PillContent {
 public:
  PillContent(GtkWidget* body, const PillReveal& reveal);
  ~PillContent();
  GtkWidget* line() const { return line_; }
  GtkWidget* wave() const { return wave_; }
  void SetProgressOpacity(double opacity);
  PillPreview<std::string>& preview() { return preview_; }
  void StepPreview(double now);
  void LayoutPreview();
  void Configure(FlValue* style);
  void Render(FlValue* values, bool live, bool pending);
  void Clear();

 private:
  static gboolean Tick(GtkWidget* widget, GdkFrameClock* clock, gpointer data);
  static gboolean Text(GtkWidget* widget, cairo_t* cr, gpointer data);
  static gboolean Ribbon(GtkWidget* widget, cairo_t* cr, gpointer data);
  void Animate();
  void UpdateText(const std::string& value, bool status);
  std::vector<std::string> Wrap(const std::string& value);
  void DrawRow(cairo_t* cr, int index, int width, int height);
  void Progress(cairo_t* cr, int width, int height);
  PangoLayout* Layout(const std::string& value);

  GtkWidget* line_;
  GtkWidget* wave_;
  GtkWidget* body_;
  const PillReveal& reveal_;
  double progress_opacity_ = 0;
  PangoLayout* layout_ = nullptr;
  PangoLayout* departing_ = nullptr;
  PangoLayout* status_ = nullptr;
  GdkRGBA ink_{};
  GdkRGBA accent_{};
  PillPreview<std::string> preview_;
  std::string progress_;
  PillMotion motion_;
  guint tick_ = 0;
  bool active_ = false;
  bool live_ = false;
  bool pending_ = false;
  bool waiting_ = false;
  bool reduced_ = false;
  int font_ = 15;
  double volume_ = 0;
};
