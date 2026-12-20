#include "overlay.h"

#include <algorithm>
#include <utility>

#include "channel_values.h"
#include "pill_content.h"
#include "pill_icons.h"
#include "pill_position.h"

namespace {
std::string Hex(FlValue* style, const char* role) {
  g_autofree char* text = g_strdup_printf(
      "#%06x", static_cast<unsigned>(Number(style, role)) & 0x00ffffff);
  return text;
}

void Apply(GtkWidget* widget, gpointer user) {
  gtk_style_context_add_provider(gtk_widget_get_style_context(widget),
                                 GTK_STYLE_PROVIDER(user),
                                 GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
  if (GTK_IS_CONTAINER(widget)) {
    gtk_container_foreach(GTK_CONTAINER(widget), Apply, user);
  }
}

using pill_icons::Glyph;

struct IconPath {
  cairo_t* cr;
  void Move(float x, float y) { cairo_move_to(cr, x, y); }
  void Line(float x, float y) { cairo_line_to(cr, x, y); }
  void Curve(float a, float b, float c, float d, float x, float y) {
    cairo_curve_to(cr, a, b, c, d, x, y);
  }
  void Close() { cairo_close_path(cr); }
};

// Match the Windows controls even when GTK has no symbolic theme or SVG
// loader. Keep native buttons for actions, tooltips and accessibility.
struct GlyphMotion {
  PillExpansion& playback;
  PillExpansion hover{};
  guint tick = 0;
  bool reduced = false;

  static gboolean Step(GtkWidget* image, GdkFrameClock* clock, gpointer data) {
    auto& motion = *static_cast<GlyphMotion*>(data);
    motion.hover.Step(gdk_frame_clock_get_frame_time(clock) / 1e6);
    gtk_widget_queue_draw(image);
    if (motion.hover.Moving()) return G_SOURCE_CONTINUE;
    motion.tick = 0;
    return G_SOURCE_REMOVE;
  }

  static void State(GtkWidget* button, GtkStateFlags, gpointer data) {
    auto& motion = *static_cast<GlyphMotion*>(data);
    auto* image = gtk_button_get_image(GTK_BUTTON(button));
    if (!image) return;
    const auto flags = gtk_widget_get_state_flags(button);
    const bool inside = !motion.reduced && (flags & GTK_STATE_FLAG_PRELIGHT) &&
                        !(flags & GTK_STATE_FLAG_INSENSITIVE);
    if (inside == motion.hover.Target()) return;
    motion.hover.Set(inside, g_get_monotonic_time() / 1e6, motion.reduced);
    if (!motion.tick && motion.hover.Moving())
      motion.tick = gtk_widget_add_tick_callback(image, Step, data, nullptr);
  }
};

gboolean DrawGlyph(GtkWidget* image, cairo_t* cr, gpointer data) {
  const auto icon = static_cast<Glyph>(
      GPOINTER_TO_INT(g_object_get_data(G_OBJECT(image), "glyph")));
  GdkRGBA ink;
  gtk_style_context_get_color(gtk_widget_get_style_context(image),
                              gtk_widget_get_state_flags(image), &ink);
  gdk_cairo_set_source_rgba(cr, &ink);
  cairo_translate(cr, gtk_widget_get_allocated_width(image) * .5,
                  gtk_widget_get_allocated_height(image) * .5);
  cairo_set_line_cap(cr, CAIRO_LINE_CAP_ROUND);
  const auto& motion = *static_cast<GlyphMotion*>(data);
  const auto play = static_cast<float>(motion.playback.Amount());
  const auto scale = pill_icons::Scale(icon, play);
  cairo_scale(cr, scale, scale);
  cairo_set_line_width(cr, pill_icons::kStroke / scale);
  cairo_set_line_join(cr, CAIRO_LINE_JOIN_ROUND);
  cairo_translate(cr, -12, -12);
  IconPath path{cr};
  const auto hover = static_cast<float>(motion.hover.Amount());
  if (icon == Glyph::kPlayback) {
    const auto zoom = .10 * (1. - play) * hover;
    cairo_translate(cr, 2 * play * hover - 12 * zoom, -12 * zoom);
    cairo_scale(cr, 1 + zoom, 1 + zoom);
  }
  pill_icons::Draw(path, icon, play, hover);
  cairo_stroke(cr);
  if (icon == Glyph::kPlayback && play < 1.f) {
    ink.alpha *= 1. - play;
    gdk_cairo_set_source_rgba(cr, &ink);
    pill_icons::InnerEdges(path, play);
    cairo_stroke(cr);
  }
  return TRUE;
}

void SetIcon(GtkWidget* button, Glyph icon, const char* name) {
  auto* image = gtk_button_get_image(GTK_BUTTON(button));
  g_object_set_data(G_OBJECT(image), "glyph",
                    GINT_TO_POINTER(static_cast<int>(icon)));
  gtk_widget_queue_draw(image);
  gtk_widget_set_tooltip_text(button, name);
  atk_object_set_name(gtk_widget_get_accessible(button), name);
}
}  // namespace

struct Overlay::Window {
  // GTK tears down the buttons in PillPosition's destructor. Signal state
  // must still be alive when those widgets lose their hover state.
  PillExpansion playback;
  GlyphMotion discard_glyph{playback};
  GlyphMotion pause_glyph{playback};
  GlyphMotion main_glyph{playback};
  PillPosition position;
  GtkWidget* shell = position.window();
  GtkWidget* surface = nullptr;
  GtkWidget* body = nullptr;
  GtkWidget* ribbon = nullptr;
  PillExpansion controls;
  GtkWidget* grant = nullptr;
  GtkWidget* prompt = nullptr;
  GtkWidget* title = nullptr;
  GtkWidget* help = nullptr;
  GtkWidget* accept = nullptr;
  GtkWidget* cancel = nullptr;
  GtkWidget* dismiss = nullptr;
  GtkWidget* pause = nullptr;
  GtkWidget* main = nullptr;
  std::unique_ptr<PillContent> content;
  GtkWidget* elapsed = nullptr;
  GtkCssProvider* css = nullptr;
  Overlay* owner;
  bool active = false;
  bool waiting = false;
  bool dismissible = false;
  bool paused = false;
  bool showing = false;
  PillVisibility visibility;
  guint fade = 0;

  explicit Window(Overlay* parent) : owner(parent) {
    if (!shell) return;
    gtk_widget_set_name(shell, "pill");
    surface = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_widget_set_name(surface, "pill-surface");
    gtk_widget_set_valign(surface, GTK_ALIGN_END);
    position.TrackSurface(surface);
    gtk_container_add(GTK_CONTAINER(shell), surface);
    BuildGrant();
    body = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, pill_layout::kInset);
    gtk_widget_set_name(body, "controls");
    content = std::make_unique<PillContent>(body, position.reveal());
    gtk_box_pack_start(GTK_BOX(surface), content->line(), FALSE, FALSE, 0);
    gtk_box_pack_end(GTK_BOX(surface), body, FALSE, FALSE, 0);
    dismiss = Button("cancel", discard_glyph);
    gtk_widget_set_name(dismiss, "discard");
    ribbon = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 5);
    gtk_box_pack_start(GTK_BOX(body), ribbon, TRUE, TRUE, 6);
    gtk_box_pack_start(GTK_BOX(ribbon), content->wave(), TRUE, TRUE, 0);
    elapsed = gtk_label_new("00:00");
    gtk_widget_set_margin_start(elapsed, 6);
    gtk_widget_set_margin_end(elapsed, 2);
    gtk_box_pack_start(GTK_BOX(ribbon), elapsed, FALSE, FALSE, 0);
    pause = Button("pause", pause_glyph);
    main = Button("click", main_glyph);
    gtk_widget_set_name(main, "record");
    css = gtk_css_provider_new();
    Apply(shell, css);
    gtk_widget_show_all(surface);
    Style();
  }

  ~Window() {
    if (fade) gtk_widget_remove_tick_callback(shell, fade);
    g_clear_object(&css);
  }

  GtkWidget* Panel(GtkWidget* child) {
    auto* panel = gtk_revealer_new();
    gtk_revealer_set_transition_type(GTK_REVEALER(panel),
                                     GTK_REVEALER_TRANSITION_TYPE_SLIDE_UP);
    gtk_widget_set_margin_bottom(child, 4);
    gtk_container_add(GTK_CONTAINER(panel), child);
    gtk_box_pack_start(GTK_BOX(surface), panel, FALSE, FALSE, 0);
    return panel;
  }

  void Expand(GtkWidget* panel, bool open) {
    const bool animate = showing && !Flag(owner->style_, "reducedMotion");
    auto* revealer = GTK_REVEALER(panel);
    gtk_revealer_set_transition_duration(revealer, animate ? 160 : 0);
    gtk_revealer_set_reveal_child(revealer, open);
  }

  void BuildGrant() {
    grant = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);
    gtk_widget_set_name(grant, "grant");
    prompt = Panel(grant);
    title = gtk_label_new(nullptr);
    help = gtk_label_new(nullptr);
    gtk_widget_set_name(help, "description");
    gtk_label_set_line_wrap(GTK_LABEL(help), TRUE);
    gtk_label_set_max_width_chars(GTK_LABEL(help), 40);
    gtk_label_set_xalign(GTK_LABEL(title), 0);
    gtk_label_set_xalign(GTK_LABEL(help), 0);
    gtk_box_pack_start(GTK_BOX(grant), title, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(grant), help, FALSE, FALSE, 0);
    auto* row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
    gtk_box_set_homogeneous(GTK_BOX(row), TRUE);
    gtk_box_pack_start(GTK_BOX(grant), row, FALSE, FALSE, 0);
    cancel = gtk_button_new();
    accept = gtk_button_new();
    gtk_widget_set_name(accept, "allow");
    Connect(cancel, "pasteDismiss");
    Connect(accept, "pasteAllow");
    gtk_box_pack_start(GTK_BOX(row), cancel, TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(row), accept, TRUE, TRUE, 0);
  }

  GtkWidget* Button(const char* id, GlyphMotion& glyph) {
    auto* button = gtk_button_new();
    gtk_button_set_always_show_image(GTK_BUTTON(button), TRUE);
    auto* image = gtk_drawing_area_new();
    // Keep the entire glyph inside the button's input window.
    gtk_widget_set_has_window(image, FALSE);
    gtk_widget_set_size_request(image, 24, 24);
    g_signal_connect(image, "draw", G_CALLBACK(DrawGlyph), &glyph);
    g_signal_connect(button, "state-flags-changed",
                     G_CALLBACK(GlyphMotion::State), &glyph);
    gtk_button_set_image(GTK_BUTTON(button), image);
    gtk_widget_set_can_focus(button, FALSE);
    gtk_widget_set_size_request(button, pill_layout::kTarget, pill_layout::kTarget);
    gtk_widget_set_valign(button, GTK_ALIGN_CENTER);
    g_signal_connect(
        button, "enter-notify-event",
        G_CALLBACK(+[](GtkWidget* widget, GdkEventCrossing* event, gpointer) {
          g_autoptr(GdkCursor) cursor =
              gdk_cursor_new_from_name(gtk_widget_get_display(widget), "pointer");
          gdk_window_set_cursor(event->window, cursor);
          return FALSE;
        }), nullptr);
    Connect(button, id);
    gtk_box_pack_start(GTK_BOX(body), button, FALSE, FALSE, 0);
    return button;
  }

  void Connect(GtkWidget* button, const char* id) {
    PillPosition::TrackButton(button);
    g_object_set_data(G_OBJECT(button), "action", const_cast<char*>(id));
    g_signal_connect(button, "clicked",
                     G_CALLBACK(+[](GtkButton* sender, gpointer user) {
                       auto* self = static_cast<Window*>(user);
                       const auto* command = static_cast<const char*>(
                           g_object_get_data(G_OBJECT(sender), "action"));
                       if (GTK_WIDGET(sender) == self->dismiss && self->dismissible)
                         command = "dismiss";
                       if (self->showing) self->owner->action_(command);
                     }),
                     this);
  }

  void Style() {
    auto* style = owner->style_;
    if (!shell || !style) return;
    position.SetPreset(Label(style, "position"));
    for (auto* glyph : {&discard_glyph, &pause_glyph, &main_glyph}) {
      glyph->reduced = Flag(style, "reducedMotion");
      if (glyph->reduced) glyph->hover = {};
    }
    gtk_window_set_title(GTK_WINDOW(shell), Label(style, "title"));
    atk_object_set_name(gtk_widget_get_accessible(surface), Label(style, "move"));
    gtk_label_set_text(GTK_LABEL(title), Label(style, "grantTitle"));
    gtk_label_set_text(GTK_LABEL(help), Label(style, "grantHelp"));
    gtk_button_set_label(GTK_BUTTON(cancel), Label(style, "grantCancel"));
    gtk_button_set_label(GTK_BUTTON(accept), Label(style, "grantAccept"));
    Icons();
    const auto accent = Hex(style, "accent");
    const auto base = Hex(style, "base");
    char stroke[G_ASCII_DTOSTR_BUF_SIZE];
    g_ascii_dtostr(stroke, sizeof stroke,
                   std::clamp(Decimal(style, "lineWidth"), .5, 2.));
    content->Configure(style);
    gtk_widget_set_size_request(shell, -1,
                                pill_layout::kBar + content->preview().Maximum());
    const int size =
        std::clamp(static_cast<int>(14 * Decimal(style, "scale")), 14, 28);
    std::string rules =
        "window#pill { background: transparent; padding: 0; border: 0; "
        "box-shadow: none; } "
        "#pill-surface { background: linear-gradient(135deg, mix(" + base + ", " +
        accent + ", .13), " + base + " 64%, mix(" + base + ", " + accent +
        ", .035)); box-shadow: inset 0 0 0 " + stroke + "px " +
        Hex(style, "line") + "; padding: 0; border-radius: " +
        std::to_string(PillPosition::kRadius) + "px; } "
        "#pill label, #pill button { font-family: Geist, sans-serif; color: " +
        Hex(style, "ink") + "; font-size: " + std::to_string(size) +
        "px; font-weight: 600; font-feature-settings: \"tnum\"; } "
        "#pill button { background: alpha(" + Hex(style, "ink") +
        ", .065); padding: 0; border: 0; min-height: 0; min-width: 0; "
        "border-radius: 100px; box-shadow: none; -gtk-icon-shadow: none; } "
        "#pill #controls button:not(:hover) { background-color: transparent; } "
        "#pill button:hover { background: alpha(" +
        accent +
        ", 0.18); } "
        "#pill button#discard:hover:not(:disabled) { color: " +
        Hex(style, "danger") + "; } "
        "#pill #controls button#record { background-color: " +
        accent + "; color: " + Hex(style, "onAccent") +
        "; } "
        "#pill #controls button#record:hover { background-color: shade(" +
        accent + ", 0.88); } #pill button:disabled { opacity: .46; }"
        "#pill #controls button { border: " + std::to_string(pill_layout::kRing) +
        "px solid transparent; "
        "background-clip: padding-box; }"
        "#pill #grant { padding: 14px 18px 4px; }"
        "#pill #description { font-weight: 400; }"
        "#pill #grant button { min-height: 36px; }"
        "#pill #allow { background: " + accent + "; }"
        "#pill #allow:hover { background: shade(" + accent + ", .9); }"
        "#pill #allow, #pill #allow label { color: " +
        Hex(style, "onAccent") + "; }";
    gtk_css_provider_load_from_data(css, rules.c_str(), -1, nullptr);
    if (showing) AnimateLayout(!controls.Target(), content->preview().Expanded());
    if (Flag(style, "reducedMotion") && (showing || fade)) {
      Transition(showing);
    }
  }

  static gboolean Tick(GtkWidget* widget, GdkFrameClock* clock, gpointer data) {
    auto& self = *static_cast<Window*>(data);
    const double now = gdk_frame_clock_get_frame_time(clock) / 1e6;
    const bool repaint = self.visibility.Moving() || self.controls.Moving();
    self.visibility.Step(now);
    self.controls.Step(now);
    self.content->StepPreview(now);
    if (self.playback.Moving()) {
      self.playback.Step(now);
      gtk_widget_queue_draw(self.pause);
    }
    if (repaint) self.PaintControls();
    if (self.visibility.Moving() || self.controls.Moving() ||
        self.content->preview().Moving() || self.playback.Moving())
      return G_SOURCE_CONTINUE;
    self.fade = 0;
    if (!self.showing) self.Hide();
    return G_SOURCE_REMOVE;
  }

  void PaintControls() {
    const auto frame = visibility.Frame();
    position.Reveal(surface, frame);
    for (auto* child : {dismiss, main, content->line(), grant})
      gtk_widget_set_opacity(child, frame.controls);
    gtk_widget_set_opacity(elapsed, frame.details);
    const auto alpha = controls.Amount();
    gtk_widget_set_opacity(ribbon, alpha);
    gtk_widget_set_opacity(pause, alpha * frame.details);
    content->SetProgressOpacity(1. - alpha);
  }

  void AnimateLayout(bool pending, bool expanded) {
    const bool instant = !showing || Flag(owner->style_, "reducedMotion");
    const double now = g_get_monotonic_time() / 1e6;
    const double previous = controls.Amount();
    controls.Set(!pending, now, instant);
    playback.Set(paused, now, instant || !active || pending);
    auto& preview = content->preview();
    preview.Show(expanded, now, instant);
    content->LayoutPreview();
    if (previous != controls.Amount()) PaintControls();
    if (!fade && (controls.Moving() || preview.Moving() || playback.Moving()))
      fade = gtk_widget_add_tick_callback(shell, Tick, this, nullptr);
  }

  void Hide() {
    gtk_widget_hide(shell);
    for (auto* glyph : {&discard_glyph, &pause_glyph, &main_glyph})
      glyph->hover = {};
    content->Clear();
  }

  void Transition(bool visible) {
    showing = visible;
    const bool compact = !content->preview().Expanded() &&
                         !gtk_revealer_get_reveal_child(GTK_REVEALER(prompt));
    visibility.Set(visible, g_get_monotonic_time() / 1e6,
                   Flag(owner->style_, "reducedMotion"), compact);
    PaintControls();
    // The click handler checks showing. Disabling the shell here would
    // flash the disabled button style during the fade.
    if (visible) gtk_widget_show(shell);
    if (visibility.Moving()) {
      if (!fade) fade = gtk_widget_add_tick_callback(shell, Tick, this, nullptr);
    } else {
      if (fade) gtk_widget_remove_tick_callback(shell, std::exchange(fade, 0u));
      if (!visible) Hide();
    }
  }

  void Icons() {
    auto* style = owner->style_;
    SetIcon(dismiss, dismissible ? Glyph::kDismiss : Glyph::kDiscard,
            Label(style, dismissible ? "dismiss" : waiting ? "discardText" : "discard"));
    if (waiting)
      SetIcon(main, Glyph::kInsert, Label(style, "insert"));
    else
      SetIcon(main, active ? Glyph::kStop : Glyph::kStart,
              Label(style, active ? "stop" : "start"));
    SetIcon(pause, Glyph::kPlayback,
            Label(style, paused ? "resume" : "pause"));
  }

  void RenderContent(FlValue* values, bool was_active, bool offer) {
    const bool live = Flag(values, "live");
    const bool processing = Flag(values, "processing");
    Expand(prompt, offer);
    gtk_widget_set_sensitive(grant, offer);
    gtk_widget_set_sensitive(body, !offer);
    content->Render(values, live, processing);
    const bool label = *Label(values, "preview") || Flag(values, "notice") ||
                       (active && !Flag(values, "activity"));
    // Keep an empty revision's height only within the same recording.
    const bool keep = was_active && active && content->preview().Expanded();
    AnimateLayout(processing, !offer && (label || keep));
    // Keep the compositor surface stationary throughout the recording.
    const int width = content->preview().SurfaceWidth();
    gtk_widget_set_size_request(surface, active || label ? width : -1, -1);
  }

  void RenderControls(FlValue* values, bool icons_changed) {
    gtk_widget_set_visible(dismiss, active || waiting || dismissible);
    gtk_widget_set_visible(pause, active);
    gtk_widget_set_sensitive(pause, Flag(values, "canPause"));
    gtk_widget_set_visible(elapsed, waiting || active);
    gtk_widget_set_sensitive(main, !Flag(values, "mainPending"));
    if (icons_changed) Icons();
    const int seconds = static_cast<int>(Number(values, "seconds"));
    g_autofree char* timer =
        g_strdup_printf("%02d:%02d", seconds / 60, seconds % 60);
    gtk_label_set_text(GTK_LABEL(elapsed), timer);
  }

  void Render(FlValue* values) {
    if (!shell) return;
    if (!Flag(values, "visible")) {
      if (showing) Transition(false);
      return;
    }
    if (!showing && fade) content->Clear();
    const bool was_active = std::exchange(active, Flag(values, "active"));
    const bool was_waiting = std::exchange(waiting, Flag(values, "waiting"));
    const bool was_dismissible =
        std::exchange(dismissible, Flag(values, "dismissible"));
    const bool was_paused = std::exchange(paused, Flag(values, "paused"));
    const bool offer = Flag(values, "offer") && !active;
    RenderContent(values, was_active, offer);
    RenderControls(values, was_active != active || was_paused != paused ||
                       was_waiting != waiting || was_dismissible != dismissible);
    if (!showing || was_active != active || was_waiting != waiting || offer)
      position.Place(!showing);
    if (!showing) Transition(true);
  }
};

Overlay::Overlay(Action action) : action_(std::move(action)) {}
Overlay::~Overlay() {
  if (style_) fl_value_unref(style_);
}

void Overlay::Configure(FlValue* values) {
  if (style_) fl_value_unref(style_);
  style_ = fl_value_ref(values);
  if (window_) window_->Style();
}

void Overlay::Present(FlValue* values) {
  if (Flag(values, "visible") && !Available()) return;
  if (window_) window_->Render(values);
}

void Overlay::Follow(std::optional<FieldPoint> point) {
  if ((point || window_) && Available()) window_->position.Follow(point);
}

bool Overlay::Available() {
  if (!window_) window_ = std::make_unique<Window>(this);
  return window_->shell != nullptr;
}

void Overlay::Reset() {
  if (window_) window_->position.Reset();
}
