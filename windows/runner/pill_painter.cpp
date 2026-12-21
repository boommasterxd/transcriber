#include "pill_painter.h"
#include "pill_icons.h"

#include <gdiplus.h>
#include <objidl.h>

#include <algorithm>
#include <array>
#include <cmath>
#include <filesystem>
#include <vector>

namespace G = Gdiplus;

// Keep the local font private and alive for the lifetime of the GDI+ painter.
struct PillFonts {
  G::PrivateFontCollection collection;
  G::FontFamily family;

  PillFonts() {
    wchar_t path[MAX_PATH]{};
    const DWORD size = GetModuleFileNameW(nullptr, path, MAX_PATH);
    if (!size || size >= MAX_PATH) return;
    const auto font = std::filesystem::path(path).parent_path() /
        L"data/flutter_assets/assets/fonts/geist/Geist-Regular.ttf";
    if (collection.AddFontFile(font.c_str()) != G::Ok) return;
    int count = 0;
    collection.GetFamilies(1, &family, &count);
  }

  const G::FontFamily* Face() const {
    return family.IsAvailable() ? &family : G::FontFamily::GenericSansSerif();
  }
};

namespace {

G::Color Color(const Map& data, const char* role, BYTE alpha = 255) {
  const auto rgb = ColorValue(data, role);
  return G::Color(alpha, GetRValue(rgb), GetGValue(rgb), GetBValue(rgb));
}

void Label(G::Graphics& canvas, const PillPainter& painter,
           const std::wstring& text, G::Color color,
           const G::RectF& box, double size) {
  if (text.empty()) return;
  G::SolidBrush ink(color);
  G::Font font(painter.fonts->Face(), static_cast<float>(size), G::FontStyleRegular,
               G::UnitPixel);
  G::StringFormat format;
  format.SetLineAlignment(G::StringAlignmentCenter);
  format.SetAlignment(G::StringAlignmentCenter);
  format.SetFormatFlags(G::StringFormatFlagsNoWrap);
  format.SetTrimming(G::StringTrimmingEllipsisCharacter);
  canvas.DrawString(text.data(), static_cast<int>(text.size()), &font, box,
                    &format, &ink);
}

void Wave(G::Graphics& canvas, const PillPainter& painter, float start,
          float end) {
  const auto& frame = painter.frame;
  const auto center = static_cast<float>(frame.height - pill_layout::kBar / 2);
  const auto middle = frame.width * .5;
  start = static_cast<float>(painter.reveal.WaveEdge(start, middle, false));
  end = static_cast<float>(painter.reveal.WaveEdge(end, middle, true));
  const double amplitude = painter.reveal.WaveHeight();
  const auto opacity = static_cast<BYTE>(165 * painter.controls.Amount());
  G::LinearGradientBrush gradient(
      G::PointF(start, center), G::PointF(end, center),
      Color(painter.style, "accent", 0), Color(painter.style, "accent", 0));
  G::Color colors[] = {Color(painter.style, "accent", 0),
                       Color(painter.style, "accent", opacity),
                       Color(painter.style, "accent", opacity),
                       Color(painter.style, "accent", 0)};
  float stops[] = {0, .28f, .65f, 1};
  gradient.SetInterpolationColors(colors, stops, 4);
  G::Pen stroke(&gradient, 1);
  std::array<G::PointF, PillMotion::kSamples + 1> points{};
  for (int line = 0; line < PillMotion::kLayers; ++line) {
    for (int step = 0; step <= PillMotion::kSamples; ++step) {
      const auto x = static_cast<double>(step) / PillMotion::kSamples;
      const auto wave = painter.motion.Wave(step, line, frame.active);
      points[step] =
          G::PointF(static_cast<float>(start + x * (end - start)),
                    static_cast<float>(center + wave * amplitude));
    }
    canvas.DrawLines(&stroke, points.data(), static_cast<int>(points.size()));
  }
}

bool RightToLeft(const std::wstring& text) {
  std::vector<WORD> types(text.size());
  if (!GetStringTypeW(CT_CTYPE2, text.data(), static_cast<int>(text.size()),
                      types.data()))
    return false;
  for (const auto type : types) {
    if (type == C2_RIGHTTOLEFT) return true;
    if (type == C2_LEFTTORIGHT) return false;
  }
  return false;
}

// Ask GDI+ how many UTF-16 units fit on one complete line, using the
// same face, size and typographic metrics as the paint pass.
std::vector<std::wstring> Wrap(const PillPainter& painter,
                               const std::wstring& text, int size) {
  G::Bitmap buffer(1, 1);
  G::Graphics metrics(&buffer);
  metrics.SetTextRenderingHint(G::TextRenderingHintClearTypeGridFit);
  G::Font font(painter.fonts->Face(), static_cast<float>(size),
               G::FontStyleRegular, G::UnitPixel);
  G::StringFormat format(G::StringFormat::GenericTypographic());
  format.SetFormatFlags(G::StringFormatFlagsLineLimit);
  format.SetTrimming(G::StringTrimmingNone);
  const auto width = static_cast<float>(painter.preview.TextWidth());
  const G::RectF box(0, 0, width, std::ceil(font.GetHeight(&metrics)) + 1);
  std::vector<std::wstring> rows;
  size_t start = 0;
  while (start < text.size()) {
    G::RectF bounds;
    int count = 0;
    const auto left = static_cast<int>(text.size() - start);
    if (metrics.MeasureString(text.data() + start, left, &font, box, &format,
                              &bounds, &count, nullptr) != G::Ok ||
        count <= 0 || count > left) {
      rows.push_back(text.substr(start));
      break;
    }
    while (count < left && text[start + count] == L' ') ++count;
    rows.push_back(text.substr(start, count));
    start += count;
  }
  return rows;
}

void Preview(G::Graphics& canvas, const PillPainter& painter) {
  const auto& preview = painter.preview;
  const auto& frame = painter.frame;
  const float visible = static_cast<float>(frame.height - pill_layout::kBar);
  if (frame.preview.empty() || visible <= 0) return;
  const auto size = static_cast<float>(preview.Font());
  G::Font font(painter.fonts->Face(), size, G::FontStyleRegular, G::UnitPixel);
  G::StringFormat format(G::StringFormat::GenericTypographic());
  format.SetLineAlignment(G::StringAlignmentCenter);
  format.SetAlignment(frame.caption ? G::StringAlignmentCenter
                                    : G::StringAlignmentNear);
  format.SetTrimming(frame.caption ? G::StringTrimmingEllipsisCharacter
                                   : G::StringTrimmingNone);
  const auto clip = canvas.Save();
  constexpr float left = pill_layout::kTextInset;
  const auto width = static_cast<float>(preview.TextWidth());
  canvas.SetClip(G::RectF(left, 0.f, width, visible));
  const bool rtl = painter.preview_rtl;
  format.SetFormatFlags(G::StringFormatFlagsNoWrap |
                        (rtl ? G::StringFormatFlagsDirectionRightToLeft : 0));
  for (int i = preview.Departing() ? -1 : 0; i < preview.Count(); ++i) {
    const auto pos = preview.Place(i, frame.height - pill_layout::kBar);
    if (pos.opacity <= 0.) continue;
    const auto& row = preview.Row(i);
    const auto alpha = static_cast<BYTE>(
        255 * pos.opacity * painter.motion.RevealAmount() * painter.reveal.controls);
    const auto ink = Color(painter.style, "ink", alpha);
    const auto y = static_cast<float>(pos.center) - size;
    const G::RectF line(left, y, width, size * 2);
    const int count = static_cast<int>(row.size());
    if (preview.Clipped() && i <= 0) {
      const auto clear = Color(painter.style, "ink", 0);
      G::LinearGradientBrush fade(G::PointF(0, 0), G::PointF(0, visible),
                                  clear, ink);
      G::Color colors[] = {clear, clear, ink, ink};
      float stops[] = {0, static_cast<float>(preview.FadeStart()) / visible,
                       static_cast<float>(preview.FadeEnd()) / visible, 1};
      fade.SetInterpolationColors(colors, stops, 4);
      canvas.DrawString(row.data(), count, &font, line, &format, &fade);
    } else {
      G::SolidBrush brush(ink);
      canvas.DrawString(row.data(), count, &font, line, &format, &brush);
    }
  }
  canvas.Restore(clip);
}

void Progress(G::Graphics& canvas, const PillPainter& painter) {
  const auto& frame = painter.frame;
  const auto opacity = painter.reveal.ProgressOpacity(
      1. - painter.controls.Amount(), !frame.progress.empty());
  if (opacity == 0.) return;
  const auto center = static_cast<float>(frame.width) * .5f;
  const auto y = static_cast<float>(frame.height - pill_layout::kBar / 2);
  const auto width = static_cast<float>(frame.width - 130);
  const float label = frame.progress.empty()
                          ? 0.f
                          : std::min(width - 44, static_cast<float>(
                                (frame.progress.size() + 1) * 8.6 * painter.text_scale));
  const auto x = center - (label == 0 ? 0 : label * .5f + 10);
  for (int i = 0; i < 3; ++i) {
    const auto t = painter.reduced ? .6f : static_cast<float>(painter.motion.Dot(i));
    const auto alpha = static_cast<BYTE>((118 + t * 137) * opacity);
    G::SolidBrush dot(Color(painter.style, "accent", alpha));
    const float r = 2.65f + t;
    canvas.FillEllipse(&dot, x + (i - 1) * 10 - r, y + 2.5f - 5 * t - r,
                       2 * r, 2 * r);
  }
  const auto ink = Color(painter.style, "ink", static_cast<BYTE>(255 * opacity));
  Label(canvas, painter, frame.progress, ink,
        G::RectF(x + 21, y - 22, label, 44), 15 * painter.text_scale);
}

void Surface(G::Graphics& canvas, const PillPainter& painter) {
  const auto& frame = painter.frame;
  const auto& style = painter.style;
  const auto width = static_cast<float>(frame.width);
  const auto height = static_cast<float>(frame.height);
  canvas.SetSmoothingMode(G::SmoothingModeAntiAlias);
  canvas.Clear(Color(style, "base"));
  const auto& reveal = painter.reveal;
  const auto offset = painter.line_width / 2;
  const auto x = static_cast<float>(reveal.InsetX(frame.width)) + offset;
  const auto y = static_cast<float>(reveal.InsetY(pill_layout::kBar)) + offset;
  const float d = pill_layout::kBar - 2 * y;
  const float right = width - d - x;
  const float bottom = height - d - y;
  G::GraphicsPath outline;
  outline.AddArc(x, y, d, d, 180.f, 90.f);
  outline.AddArc(right, y, d, d, 270.f, 90.f);
  outline.AddArc(right, bottom, d, d, 0.f, 90.f);
  outline.AddArc(x, bottom, d, d, 90.f, 90.f);
  outline.CloseFigure();
  G::Pen border(Color(style, "line"), painter.line_width);
  canvas.DrawPath(&border, &outline);
}

void Body(G::Graphics& canvas, PillPainter& painter) {
  const auto& frame = painter.frame;
  const auto& style = painter.style;
  const auto width = static_cast<float>(frame.width);
  const auto top = static_cast<float>(frame.height - pill_layout::kBar);
  Surface(canvas, painter);
  canvas.SetTextRenderingHint(G::TextRenderingHintClearTypeGridFit);
  painter.motion.Step(GetTickCount64() / 1000., frame.level, painter.reduced,
                      frame.pause && !frame.paused);
  Preview(canvas, painter);
  const auto amount = painter.controls.Amount();
  if (amount < 1.) Progress(canvas, painter);
  if (amount == 0.) return;
  float end = width - (frame.active ? 102.f : 54.f);
  if (frame.active || frame.waiting) {
    wchar_t time[32] = {};
    swprintf_s(time, L"%02d:%02d", frame.seconds / 60, frame.seconds % 60);
    const auto clock = static_cast<float>(54 * painter.text_scale);
    const auto alpha = static_cast<BYTE>(255 * amount * painter.reveal.details);
    Label(canvas, painter, time, Color(style, "ink", alpha),
          G::RectF(end - clock, top, clock, pill_layout::kBar),
          13 * painter.text_scale);
    end -= clock;
  }
  if (frame.waiting) {
    const auto alpha = static_cast<BYTE>(
        255 * painter.motion.RevealAmount() * painter.reveal.controls);
    Label(canvas, painter, frame.progress, Color(style, "ink", alpha),
          G::RectF(54.f, top, end - 58.f, pill_layout::kBar), 15 * painter.text_scale);
  } else {
    Wave(canvas, painter, frame.active || frame.dismissible ? 52.f : 12.f, end);
  }
}

struct IconPath {
  G::GraphicsPath path;
  G::PointF last;
  void Move(float x, float y) {
    path.StartFigure();
    last = G::PointF(x, y);
  }
  void Line(float x, float y) {
    const G::PointF end(x, y);
    path.AddLine(last, end);
    last = end;
  }
  void Curve(float a, float b, float c, float d, float x, float y) {
    const G::PointF end(x, y);
    path.AddBezier(last, G::PointF(a, b), G::PointF(c, d), end);
    last = end;
  }
  void Close() { path.CloseFigure(); }
};

pill_icons::Glyph ButtonIcon(const PillPainter& painter, PillButton id) {
  using pill_icons::Glyph;
  if (id == PillButton::kDiscard)
    return painter.frame.dismissible ? Glyph::kDismiss : Glyph::kDiscard;
  if (id == PillButton::kPause) return Glyph::kPlayback;
  if (painter.frame.waiting) return Glyph::kInsert;
  return painter.frame.active ? Glyph::kStop : Glyph::kStart;
}

bool Pressed(const DRAWITEMSTRUCT& item) {
  if ((item.itemState & ODS_DISABLED) || GetCapture() != item.hwndItem)
    return false;
  POINT pointer{};
  RECT bounds{};
  return GetCursorPos(&pointer) && ScreenToClient(item.hwndItem, &pointer) &&
         GetClientRect(item.hwndItem, &bounds) && PtInRect(&bounds, pointer);
}

void Icon(G::Graphics& canvas, const PillPainter& painter, PillButton id,
          bool pressed) {
  const bool main = id == PillButton::kMain;
  const auto& style = painter.style;
  const auto amount = painter.ButtonOpacity(id);
  if (amount == 0.) return;
  const auto& motion = painter.hover[static_cast<int>(id) - 1];
  const bool discard = id == PillButton::kDiscard && motion.Target();
  const auto ink = main ? "onAccent" : (discard ? "danger" : "ink");
  const auto color = Color(style, ink, static_cast<BYTE>(255 * amount));
  IconPath icon;
  const auto play = static_cast<float>(painter.playback.Amount());
  const auto glyph = ButtonIcon(painter, id);
  const auto scale = pill_icons::Scale(glyph, play);
  G::Pen pen(color, pill_icons::kStroke / scale);
  pen.SetLineCap(G::LineCapRound, G::LineCapRound, G::DashCapRound);
  const auto highlight = static_cast<float>(motion.Amount());
  const auto hover = painter.reduced ? 0.f : highlight;
  float alpha = pressed ? 92.f : 46.f * highlight;
  if (main) {
    const auto shade = pressed ? 54.f : 25 * hover;
    alpha = painter.frame.pending ? 117.f : 255.f - shade;
  }
  G::SolidBrush fill(Color(style, "accent", static_cast<BYTE>(alpha * amount)));
  canvas.FillEllipse(&fill, pill_layout::kRing, pill_layout::kRing,
                     pill_layout::kDisc, pill_layout::kDisc);
  pen.SetLineJoin(G::LineJoinRound);
  pill_icons::Draw(icon, glyph, play, hover);
  const auto saved = canvas.Save();
  constexpr float center = pill_layout::kTarget / 2.f;
  canvas.TranslateTransform(center, center);
  canvas.ScaleTransform(scale, scale);
  canvas.TranslateTransform(-12.f, -12.f);
  if (id == PillButton::kPause) {
    const auto zoom = .10f * (1 - play) * hover;
    canvas.TranslateTransform(2 * play * hover - 12 * zoom, -12 * zoom);
    canvas.ScaleTransform(1 + zoom, 1 + zoom);
  }
  canvas.DrawPath(&pen, &icon.path);
  if (id == PillButton::kPause && play < 1.f) {
    IconPath edges;
    pill_icons::InnerEdges(edges, play);
    pen.SetColor(Color(style, "ink", static_cast<BYTE>(255 * amount * (1. - play))));
    canvas.DrawPath(&pen, &edges.path);
  }
  canvas.Restore(saved);
}
}  // namespace

PillPainter::PillPainter() {
  G::GdiplusStartupInput input;
  if (G::GdiplusStartup(&token_, &input, nullptr) == G::Ok) {
    fonts = std::make_unique<PillFonts>();
  } else {
    token_ = 0;
  }
}

PillPainter::~PillPainter() {
  fonts.reset();
  if (token_) G::GdiplusShutdown(token_);
}

int PillPainter::Pixels(int value) const {
  return static_cast<int>(std::lround(value * scale));
}

void PillPainter::PreparePreview(bool visible, double now, bool instant) {
  const int size = static_cast<int>(15 * text_scale);
  if (preview.Update(frame.preview, frame.caption, size,
                     [this, size](const auto& text) { return Wrap(*this, text, size); }))
    preview_rtl = RightToLeft(frame.preview);
  preview.Show(visible, now, instant);
}

void PillPainter::Background(HWND window) {
  PAINTSTRUCT paint{};
  HDC dc = BeginPaint(window, &paint);
  {
    G::Bitmap buffer(Pixels(frame.width), Pixels(frame.height));
    G::Graphics canvas(&buffer);
    const auto zoom = static_cast<float>(scale);
    canvas.ScaleTransform(zoom, zoom);
    Body(canvas, *this);
    G::Graphics output(dc);
    const int top = Pixels(frame.reserved) - Pixels(frame.height);
    output.DrawImage(&buffer, 0, top, Pixels(frame.width), Pixels(frame.height));
  }
  EndPaint(window, &paint);
}

void PillPainter::Button(const DRAWITEMSTRUCT& item) {
  if (item.CtlID == 0 || item.CtlID > hover.size()) return;
  G::Graphics canvas(item.hDC);
  const auto zoom = static_cast<float>(scale);
  canvas.ScaleTransform(zoom, zoom);
  canvas.SetSmoothingMode(G::SmoothingModeAntiAlias);
  // The full-size child windows reach the edge. Paint their portion of
  // the outline in the same coordinate system as the parent.
  const auto id = static_cast<PillButton>(item.CtlID);
  const int left = id == PillButton::kMain ? pill_layout::MainLeft(frame.width)
                 : id == PillButton::kPause ? pill_layout::PauseLeft(frame.width) : 0;
  const auto saved = canvas.Save();
  canvas.TranslateTransform(-static_cast<float>(left),
                            static_cast<float>(pill_layout::kBar - frame.height));
  Surface(canvas, *this);
  canvas.Restore(saved);
  Icon(canvas, *this, id, Pressed(item));
}
