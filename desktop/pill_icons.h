#pragma once

#include <initializer_list>

// Lucide 1.94.0 paths in the original 24-unit view box, with arcs expressed
// as cubic curves. License and attribution: assets/fonts/lucide/LICENSE.txt.
namespace pill_icons {
enum class Glyph { kDismiss, kDiscard, kPlayback, kStart, kStop, kInsert };

// Match the 18-unit desktop player inside its 32-unit disc. Ease the
// optical inset away as the two pause bars become the play triangle.
constexpr float kSize = 18.f;
constexpr float kStroke = 2.f * kSize / 24.f;
constexpr float Scale(Glyph glyph, float play) {
  const float optical = glyph == Glyph::kPlayback ? .9f + .1f * play : 1.f;
  return kSize / 24.f * optical;
}

template <typename Path>
void RoundedRect(Path& p, float x, float y, float w, float h, float r) {
  const float d = r * .552285f;
  const float b = y + h, a = x + w;
  p.Move(x + r, y);
  p.Line(a - r, y);
  p.Curve(a - r + d, y, a, y + r - d, a, y + r);
  p.Line(a, b - r);
  p.Curve(a, b - r + d, a - r + d, b, a - r, b);
  p.Line(x + r, b);
  p.Curve(x + r - d, b, x, b - r + d, x, b - r);
  p.Line(x, y + r);
  p.Curve(x, y + r - d, x + r - d, y, x + r, y);
  p.Close();
}

// Same reversible outline as PlaybackSymbol in Flutter. Cairo and GDI+
// accept cubic curves, so convert the quadratic corners at the boundary.
template <typename Path>
void Playback(Path& p, float t) {
  const float left = 10 + 2 * t, right = 14 - 2 * t, y = 4 + 1.6f * t;
  const auto quad = [&](float x0, float y0, float cx, float cy, float x1,
                        float y1) {
    p.Curve((x0 + 2 * cx) / 3, (y0 + 2 * cy) / 3,
            (x1 + 2 * cx) / 3, (y1 + 2 * cy) / 3, x1, y1);
  };
  const float top = 3 + 2.6f * t;
  const float corner = 3 + .27f * t, bottom = 24 - corner;
  const float tip = 3 + 7.27f * t, tip_x = 19 + 2 * t;
  p.Move(left, y);
  quad(left, y, left, top, 9 + 3 * t, top);
  p.Line(6 + 2 * t, corner);
  quad(6 + 2 * t, corner, 5, 3 - 1.46f * t, 5, 4 + t);
  p.Line(5, 20 - t);
  quad(5, 20 - t, 5, 21 + 1.46f * t, 6 + 2 * t, bottom);
  p.Line(9 + 3 * t, 24 - top);
  quad(9 + 3 * t, 24 - top, left, 24 - top, left, 24 - y);
  p.Move(right, y);
  quad(right, y, right, top, 15 - 3 * t, top);
  p.Line(18 + 2 * t, tip);
  quad(18 + 2 * t, tip, tip_x, 3 + 7.86f * t, tip_x, 4 + 8 * t);
  p.Line(tip_x, 20 - 8 * t);
  quad(tip_x, 20 - 8 * t, tip_x, 21 - 7.86f * t, 18 + 2 * t, 24 - tip);
  p.Line(15 - 3 * t, 24 - top);
  quad(15 - 3 * t, 24 - top, right, 24 - top, right, 24 - y);
}

template <typename Path>
void InnerEdges(Path& p, float t) {
  const auto y = 4 + 1.6f * t;
  p.Move(10 + 2 * t, y);
  p.Line(10 + 2 * t, 24 - y);
  p.Move(14 - 2 * t, y);
  p.Line(14 - 2 * t, 24 - y);
}

// A reversible gesture in the same 24-unit space as the Flutter controls.
// Only stroke coordinates move. Hosts never resize or replace the buttons.
template <typename Path>
void Discard(Path& p, float hover) {
  const float lift = 1.5f * hover;
  for (const float x : {10.f, 14.f}) {
    p.Move(x, 11);
    p.Line(x, 17);
  }
  p.Move(19, 6 + hover);
  p.Line(19, 20);
  p.Curve(19, 21.105f, 18.105f, 22, 17, 22);
  p.Line(7, 22);
  p.Curve(5.895f, 22, 5, 21.105f, 5, 20);
  p.Line(5, 6 + hover);
  p.Move(3, 6 - lift);
  p.Line(21, 6 - lift);
  p.Move(8, 6 - lift);
  p.Line(8, 4 - lift);
  p.Curve(8, 2.895f - lift, 8.895f, 2 - lift, 10, 2 - lift);
  p.Line(14, 2 - lift);
  p.Curve(15.105f, 2 - lift, 16, 2.895f - lift, 16, 4 - lift);
  p.Line(16, 6 - lift);
}

template <typename Path>
void Draw(Path& p, Glyph icon, float play, float hover = 0) {
  switch (icon) {
    case Glyph::kStart:
      RoundedRect(p, 9 - hover, 2 - hover, 6 + 2 * hover, 13, 3 + hover);
      p.Move(19, 10);
      p.Line(19, 12);
      p.Curve(19, 15.866f, 15.866f, 19, 12, 19);
      p.Curve(8.134f, 19, 5, 15.866f, 5, 12);
      p.Line(5, 10);
      p.Move(12, 19);
      p.Line(12, 22);
      break;
    case Glyph::kDismiss:
      p.Move(6, 6);
      p.Line(18, 18);
      p.Move(6, 18);
      p.Line(18, 6);
      break;
    case Glyph::kDiscard:
      Discard(p, hover);
      break;
    case Glyph::kPlayback:
      Playback(p, play);
      break;
    case Glyph::kStop:
      RoundedRect(p, 5 + hover, 5 + hover, 14 - 2 * hover, 14 - 2 * hover, 2);
      break;
    case Glyph::kInsert:
      p.Move(20, 6 - 2 * hover);
      p.Line(9, 17 - 2 * hover);
      p.Line(4, 12 - 2 * hover);
      break;
  }
}
}  // namespace pill_icons
