#include "pill_content.h"

#include <algorithm>
#include <cmath>
#include <utility>

#include "channel_values.h"

namespace {
GdkRGBA Tone(FlValue* style, const char* role) {
  const auto rgb = Number(style, role);
  return {((rgb >> 16) & 255) / 255., ((rgb >> 8) & 255) / 255.,
          (rgb & 255) / 255., 1};
}

void Source(cairo_t* cr, const GdkRGBA& c, double alpha) {
  cairo_set_source_rgba(cr, c.red, c.green, c.blue, alpha);
}

struct Caption {
  const char* text;
  const char* status;
  const char* progress;
  bool message;
  bool waiting;
  bool draft_gap;
};

Caption ReadCaption(FlValue* values, bool pending) {
  const auto* draft = Label(values, "preview");
  const auto* status = Label(values, "status");
  const bool notice = Flag(values, "notice");
  const bool activity = Flag(values, "activity");
  const bool waiting = Flag(values, "waiting");
  const bool message = notice || !*draft;
  // An empty revision must not flash the hidden activity label.
  const bool silent = message && activity && !waiting;
  const bool explain = pending && !message && !activity;
  return {silent ? "" : (message ? status : draft), status,
          waiting ? Label(values, "hint") : (explain ? status : ""),
          message, waiting, silent && !*draft && !notice};
}

void PaintWave(cairo_t* cr, double width, int height, const GdkRGBA& c,
               const PillMotion& motion, bool live) {
  auto* gradient = cairo_pattern_create_linear(0, 0, width, 0);
  for (double stop : {0., .26, .68, 1.}) {
    const double alpha = stop == 0 || stop == 1 ? 0 : .78;
    cairo_pattern_add_color_stop_rgba(gradient, stop, c.red, c.green, c.blue,
                                     alpha);
  }
  cairo_set_source(cr, gradient);
  cairo_pattern_destroy(gradient);
  cairo_set_line_width(cr, 1);
  for (int line = 0; line < PillMotion::kLayers; ++line) {
    cairo_move_to(cr, 0, height * .5);
    for (int point = 1; point <= PillMotion::kSamples; ++point) {
      const auto x = static_cast<double>(point) / PillMotion::kSamples;
      const auto y = motion.Wave(point, line, live);
      cairo_line_to(cr, width * x, height * .5 + y);
    }
  }
  cairo_stroke(cr);
}
}  // namespace

PillContent::PillContent(GtkWidget* body, const PillReveal& reveal)
    : line_(gtk_drawing_area_new()), wave_(gtk_drawing_area_new()), body_(body),
      reveal_(reveal) {
  // Draw progress behind the controls. No overlay window spans their hit areas.
  gtk_widget_set_has_window(wave_, FALSE);
  gtk_widget_set_has_window(line_, FALSE);
  gtk_widget_set_size_request(wave_, 134, 40);

  gtk_widget_set_margin_start(line_, pill_layout::kTextInset);
  gtk_widget_set_margin_end(line_, pill_layout::kTextInset);
  g_signal_connect(line_, "draw", G_CALLBACK(Text), this);
  g_signal_connect(body_, "draw", G_CALLBACK(Ribbon), this);
  g_signal_connect(wave_, "draw", G_CALLBACK(Ribbon), this);
  atk_object_set_role(gtk_widget_get_accessible(line_), ATK_ROLE_LABEL);
}

PillContent::~PillContent() { Clear(); }

void PillContent::SetProgressOpacity(double opacity) {
  if (progress_opacity_ == opacity) return;
  progress_opacity_ = opacity;
  gtk_widget_queue_draw(body_);
}

void PillContent::Configure(FlValue* style) {
  ink_ = Tone(style, "ink");
  accent_ = Tone(style, "accent");
  reduced_ = Flag(style, "reducedMotion");
  font_ = std::clamp(static_cast<int>(15 * Decimal(style, "scale")), 15, 30);
  // The overlay owns the animated row height, including during theme updates.
  UpdateText(preview_.Source(), preview_.Message());
  g_clear_object(&status_);
  if (!progress_.empty()) status_ = Layout(progress_);
  gtk_widget_queue_draw(line_);
  Animate();
}

PangoLayout* PillContent::Layout(const std::string& value) {
  auto* layout = gtk_widget_create_pango_layout(line_, value.c_str());
  pango_layout_set_single_paragraph_mode(layout, TRUE);
  auto* font = pango_font_description_new();
  pango_font_description_set_family(font, "Geist, Sans");
  pango_font_description_set_weight(font, PANGO_WEIGHT_MEDIUM);
  pango_font_description_set_absolute_size(font, font_ * PANGO_SCALE);
  pango_layout_set_font_description(layout, font);
  pango_font_description_free(font);
  return layout;
}

void PillContent::Clear() {
  if (tick_) gtk_widget_remove_tick_callback(wave_, std::exchange(tick_, 0u));
  g_clear_object(&layout_);
  g_clear_object(&departing_);
  g_clear_object(&status_);
  atk_object_set_name(gtk_widget_get_accessible(line_), "");
  atk_object_set_name(gtk_widget_get_accessible(wave_), "");
  preview_ = {};
  progress_.clear();
  motion_.Reset();
  active_ = live_ = pending_ = waiting_ = false;
}

std::vector<std::string> PillContent::Wrap(const std::string& value) {
  g_clear_object(&layout_);
  layout_ = Layout(value);
  pango_layout_set_width(layout_, preview_.TextWidth() * PANGO_SCALE);
  pango_layout_set_wrap(layout_, PANGO_WRAP_WORD_CHAR);
  // Splitting an identifier must never suggest an extra dictated hyphen.
  auto* attributes = pango_attr_list_new();
  pango_attr_list_insert(attributes, pango_attr_insert_hyphens_new(FALSE));
  pango_layout_set_attributes(layout_, attributes);
  pango_attr_list_unref(attributes);
  std::vector<std::string> rows;
  for (auto* item = pango_layout_get_lines_readonly(layout_); item;
       item = item->next) {
    auto* line = static_cast<PangoLayoutLine*>(item->data);
    rows.push_back(value.substr(line->start_index, line->length));
  }
  return rows;
}

void PillContent::UpdateText(const std::string& value, bool status) {
  const bool reset = status || status != preview_.Message();
  if (!preview_.Update(value, status, font_,
                       [this](const auto& text) { return Wrap(text); }))
    return;
  if (reset) motion_.ResetLine();
  if (status) {
    g_clear_object(&layout_);
    if (!value.empty()) {
      layout_ = Layout(value);
      pango_layout_set_width(layout_, preview_.TextWidth() * PANGO_SCALE);
      pango_layout_set_ellipsize(layout_, PANGO_ELLIPSIZE_END);
    }
  }
  g_clear_object(&departing_);
  if (preview_.Departing()) departing_ = Layout(preview_.Row(-1));
  gtk_widget_queue_draw(line_);
  atk_object_set_name(gtk_widget_get_accessible(line_), value.c_str());
}

void PillContent::Render(FlValue* values, bool live, bool pending) {
  const bool active = Flag(values, "active");
  const bool continuing = active && active_;
  if (active && !active_) motion_.Reset();
  active_ = active;
  live_ = live;
  pending_ = pending;
  volume_ = live ? std::clamp(Decimal(values, "level"), 0., 1.) : 0.;
  const auto caption = ReadCaption(values, pending);
  const bool reveal = caption.waiting &&
                      (!waiting_ || preview_.Source() != caption.status);
  waiting_ = caption.waiting;
  const bool first = !caption.message &&
                     (preview_.Source().empty() || preview_.Message());
  const bool gap = continuing && live && caption.draft_gap;
  if (!preview_.HoldDraft(gap, g_get_monotonic_time() / 1e6, reduced_))
    UpdateText(caption.text, caption.message);
  if (first || reveal) motion_.Reveal(g_get_monotonic_time() / 1e6, reduced_);
  if (progress_ != caption.progress) {
    progress_ = caption.progress;
    g_clear_object(&status_);
    if (!progress_.empty()) status_ = Layout(progress_);
    atk_object_set_name(gtk_widget_get_accessible(wave_), progress_.c_str());
  }
  Animate();
}

void PillContent::Animate() {
  const bool scrolling = motion_.Moving();
  motion_.Step(g_get_monotonic_time() / 1e6, volume_, reduced_, live_);
  if (scrolling) gtk_widget_queue_draw(line_);
  gtk_widget_queue_draw(wave_);
  if (progress_opacity_ > 0) gtk_widget_queue_draw(body_);
  if (!reduced_ && !tick_ && (live_ || pending_ || motion_.Moving()))
    tick_ = gtk_widget_add_tick_callback(wave_, Tick, this, nullptr);
}

gboolean PillContent::Tick(GtkWidget*, GdkFrameClock* clock, gpointer data) {
  auto* self = static_cast<PillContent*>(data);
  const bool scrolling = self->motion_.Moving();
  self->motion_.Step(gdk_frame_clock_get_frame_time(clock) / 1e6,
                     self->volume_, self->reduced_, self->live_);
  gtk_widget_queue_draw(self->pending_ ? self->body_ : self->wave_);
  if (scrolling) gtk_widget_queue_draw(self->line_);
  if (!self->reduced_ &&
      (self->live_ || self->pending_ || self->motion_.Moving()))
    return G_SOURCE_CONTINUE;
  self->tick_ = 0;
  return G_SOURCE_REMOVE;
}

void PillContent::StepPreview(double now) {
  const bool repaint = preview_.Departing() || preview_.Fading();
  const int height = preview_.Height();
  preview_.Step(now);
  if (height != preview_.Height()) LayoutPreview();
  if (!preview_.Departing()) g_clear_object(&departing_);
  if (repaint) gtk_widget_queue_draw(line_);
}

void PillContent::LayoutPreview() {
  const int height = preview_.Height();
  gtk_widget_set_visible(line_, height > 0);
  // GTK caches the last measured height while hidden. A 1 px placeholder
  // would match the first animation step and reuse the previous take's size.
  if (height > 0)
    gtk_widget_set_size_request(line_, preview_.TextWidth(), height);
}

void PillContent::DrawRow(cairo_t* cr, int index, int width, int height) {
  const auto pos = preview_.Place(index, height);
  if (pos.opacity <= 0.) return;
  auto* layout = index < 0 ? departing_ : layout_;
  const int row = index < 0 ? 0 : pango_layout_get_line_count(layout) -
                                      preview_.Count() + index;
  auto* line = pango_layout_get_line_readonly(layout, row);
  PangoRectangle bounds;
  pango_layout_line_get_pixel_extents(line, nullptr, &bounds);
  const bool rtl = line->resolved_dir == PANGO_DIRECTION_RTL;
  const auto x = preview_.Message() ? (width - bounds.width) * .5
                                   : (rtl ? width - bounds.width : 0.);
  const auto y = pos.center - bounds.y - bounds.height * .5;
  cairo_move_to(cr, std::round(x), std::round(y));
  const auto opacity = motion_.RevealAmount() * pos.opacity;
  if (preview_.Clipped() && index <= 0) {
    auto* fade = cairo_pattern_create_linear(0, preview_.FadeStart(), 0,
                                             preview_.FadeEnd());
    cairo_pattern_set_extend(fade, CAIRO_EXTEND_PAD);
    cairo_pattern_add_color_stop_rgba(fade, 0, ink_.red, ink_.green, ink_.blue, 0);
    cairo_pattern_add_color_stop_rgba(fade, 1, ink_.red, ink_.green, ink_.blue,
                                      opacity);
    cairo_set_source(cr, fade);
    cairo_pattern_destroy(fade);
  } else {
    Source(cr, ink_, opacity);
  }
  pango_cairo_show_layout_line(cr, line);
}

gboolean PillContent::Text(GtkWidget* widget, cairo_t* cr, gpointer data) {
  auto& self = *static_cast<PillContent*>(data);
  if (!self.layout_) return TRUE;
  const int width = gtk_widget_get_allocated_width(widget);
  const int height = gtk_widget_get_allocated_height(widget);
  cairo_rectangle(cr, 0, 0, width, height);
  cairo_clip(cr);
  const auto& preview = self.preview_;
  for (int i = preview.Departing() ? -1 : 0; i < preview.Count(); ++i)
    self.DrawRow(cr, i, width, height);
  return TRUE;
}

void PillContent::Progress(cairo_t* cr, int width, int height) {
  const auto opacity = reveal_.ProgressOpacity(progress_opacity_, status_ != nullptr);
  if (opacity == 0.) return;
  int w = 0, h = 0;
  if (status_) {
    pango_layout_set_width(status_, std::max(1, width - 48) * PANGO_SCALE);
    pango_layout_set_ellipsize(status_, PANGO_ELLIPSIZE_END);
    pango_layout_get_pixel_size(status_, &w, &h);
  }
  const auto center = (width - w - (status_ ? 18 : 0)) * .5;
  for (int i = 0; i < 3; ++i) {
    const auto t = reduced_ ? .6 : motion_.Dot(i);
    Source(cr, accent_, opacity * (.46 + .54 * t));
    cairo_arc(cr, center + (i - 1) * 10, height * .5 + 2.5 - 5 * t,
              2.65 + t, 0, 2 * G_PI);
    cairo_fill(cr);
  }
  if (!status_) return;
  Source(cr, ink_, opacity);
  cairo_move_to(cr, center + 23, (height - h) * .5);
  pango_cairo_show_layout(cr, status_);
}

gboolean PillContent::Ribbon(GtkWidget* widget, cairo_t* cr, gpointer data) {
  auto& self = *static_cast<PillContent*>(data);
  const int width = gtk_widget_get_allocated_width(widget);
  const int height = gtk_widget_get_allocated_height(widget);
  if (widget == self.body_) {
    if (self.progress_opacity_ > 0) self.Progress(cr, width, height);
    return FALSE;  // Let GtkBox draw its buttons and the waveform.
  }
  if (self.waiting_ && self.status_) {
    pango_layout_set_width(self.status_, width * PANGO_SCALE);
    pango_layout_set_alignment(self.status_, PANGO_ALIGN_CENTER);
    pango_layout_set_ellipsize(self.status_, PANGO_ELLIPSIZE_END);
    int h = 0;
    pango_layout_get_pixel_size(self.status_, nullptr, &h);
    Source(cr, self.ink_, self.motion_.RevealAmount() * self.reveal_.controls);
    cairo_move_to(cr, 0, (height - h) * .5);
    pango_cairo_show_layout(cr, self.status_);
  } else {
    const auto& reveal = self.reveal_;
    double start = 0., end = width;
    if (reveal.details < 1.) {
      int x = 0;
      gtk_widget_translate_coordinates(widget, self.body_, 0, 0, &x, nullptr);
      const auto center = gtk_widget_get_allocated_width(self.body_) * .5 - x;
      start = reveal.WaveEdge(0., center, false);
      end = reveal.WaveEdge(width, center, true);
      cairo_translate(cr, start, (1. - reveal.WaveHeight()) * height * .5);
      cairo_scale(cr, 1., reveal.WaveHeight());
    }
    PaintWave(cr, end - start, height, self.accent_, self.motion_, self.active_);
  }
  return TRUE;
}
