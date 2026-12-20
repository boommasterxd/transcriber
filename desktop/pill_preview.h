#pragma once

#include <algorithm>
#include <cmath>
#include <string>
#include <vector>

#include "pill_motion.h"

// Keep the full pointer target around the compact playback-sized disc.
namespace pill_layout {
constexpr int kTarget = 44;
constexpr int kDisc = 32;
constexpr int kInset = 4;
constexpr int kBar = kTarget;
constexpr int kStride = kTarget + kInset;
constexpr int kRing = (kTarget - kDisc) / 2;
// The outer strokes of the bin and stop glyphs sit 14.5 and 16 units
// from the edges. Keep the text between them and status messages centered.
constexpr int kTextInset = 15;
constexpr int MainLeft(int width) { return width - kTarget; }
constexpr int PauseLeft(int width) { return MainLeft(width) - kStride; }
}  // namespace pill_layout

// Each host wraps the bounded draft with its own font engine. Rows include
// their trailing spaces so two completed rows form an exact anchor when
// Flutter drops a prefix from a long take.
template <typename Text>
class PillPreview {
  using Curve = PillExpansion::Curve;

 public:
  static constexpr int kRows = 5;

  struct Placement {
    double center;
    double opacity;
  };

  int Font() const { return font_; }
  int SurfaceWidth() const { return 410 + (font_ - 15) * 6; }
  int TextWidth() const { return SurfaceWidth() - 2 * pill_layout::kTextInset; }
  int Maximum() const { return First() + (kRows - 1) * Pitch(); }
  int Height() const {
    return static_cast<int>(std::lround(height_.Amount() + extra_.Amount()));
  }
  int Count() const { return static_cast<int>(rows_.size()); }
  bool Moving() const {
    return height_.Moving() || extra_.Moving() || slide_.Moving() || Fading();
  }
  bool Fading() const { return gap_fade_.Moving(); }
  bool Expanded() const { return height_.Target(); }
  bool Departing() const { return !departing_.empty(); }
  bool Clipped() const { return clipped_; }
  double FadeStart() const { return Top() - font_ * .5; }
  double FadeEnd() const { return Top() + font_ * .25; }
  const Text& Source() const { return source_; }
  bool Message() const { return message_; }
  const Text& Row(int i) const { return i < 0 ? departing_ : rows_[i]; }

  // Providers can clear a partial just before sending its replacement.
  // Bridge that gap only for a live draft in the same take, never a notice.
  bool HoldDraft(bool gap, double now, bool instant) {
    if (!gap || message_ || source_.empty() || instant) {
      gap_fade_.Set(false, now, instant || message_ || source_.empty());
      return false;
    }
    // Let the frame clock expire an empty revision even if the microphone
    // sends no more level updates. A replacement reverses the fade in place.
    if (!gap_fade_.Target()) gap_fade_.Move(1., now, false, Curve::kSmooth, .4);
    return gap_fade_.Amount() < 1.;
  }

  template <typename Wrap>
  bool Update(const Text& text, bool message, int font, Wrap wrap) {
    if (text == source_ && message == message_ && font == font_) return false;
    const bool continuing = !message && !message_ && font == font_;
    // A withdrawn draft can leave an empty caption between two revisions.
    // Only a real status, a new font or closing the preview resets capacity.
    if ((message && !text.empty()) || font != font_) reserved_rows_ = 0;
    font_ = font;
    message_ = message;
    auto next = message ? std::vector<Text>{text}
                        : (continuing ? WrapTail(text, wrap) : wrap(text));
    const int first = std::max(0, static_cast<int>(next.size()) - kRows);
    clipped_ = !message && (first > 0 ||
        (continuing && clipped_ && next.size() == kRows && next[0] == rows_[0]));
    UpdateSlide(next, first, continuing);
    rows_.assign(next.begin() + first, next.end());
    source_ = text;
    return true;
  }

  void Show(bool visible, double now, bool instant) {
    // A word moving back over a wrap boundary must not reverse the rise.
    reserved_rows_ = visible ? std::max(reserved_rows_, Count()) : 0;
    if (!visible || !source_.empty() || !Expanded()) {
      // A second line arriving during the first rise must not restart it.
      const auto curve = message_ ? Curve::kSmooth : Curve::kPreview;
      height_.Move(visible ? First() : 0, now, instant, curve);
      extra_.Move(std::max(0, reserved_rows_ - 1) * Pitch(), now, instant, curve);
    }
    if (!visible || (message_ && !source_.empty())) gap_fade_ = {};
    if (instant) gap_fade_.Set(gap_fade_.Target(), now, true);
    if (!visible || instant) ClearSlide();
    if (advance_) {
      slide_.Set(false, now, true);
      slide_.Move(1., now, false, Curve::kPreview);
      advance_ = false;
    }
  }

  void Step(double now) {
    height_.Step(now);
    extra_.Step(now);
    gap_fade_.Step(now);
    slide_.Step(now);
    if (!slide_.Moving()) departing_.clear();
  }

  // The first row opens above the fixed controls. Subsequent rows move
  // with the top edge and enter at the bottom of the growing viewport.
  Placement Place(int index, int height) const {
    const double progress = Departing() ? slide_.Amount() : 1.;
    // Scroll all rows together through a stationary mask at the top.
    const double y = Top() + (index + 1. - progress) * Pitch();
    // Anchor the first baseline to the controls until the top inset is open.
    // Reveal only complete glyphs, never the clipped top or bottom of a word.
    const auto center = y - std::max(0, First() - height);
    const auto safe = font_ * .65;
    const auto alpha = index == 0 && !Departing()
        ? (center - safe) / (Top() - safe)
        : (height - center - safe) / (First() - Top() - safe);
    return {center, std::clamp(alpha, 0., 1.) * (1. - gap_fade_.Amount())};
  }

 private:
  int First() const { return 2 * font_ + 9; }
  // Preserve the text inset as the controls move closer to the edges.
  double Top() const { return First() * .5 + pill_layout::kInset; }
  int Pitch() const { return (font_ * 7 + 4) / 5; }

  template <typename Wrap>
  std::vector<Text> WrapTail(const Text& text, Wrap wrap) const {
    if (Count() == kRows) {
      const auto start = text.find(rows_[0] + rows_[1]);
      if (start != Text::npos && start > 0) {
        auto tail = wrap(text.substr(start));
        if (static_cast<int>(tail.size()) >= kRows) return tail;
      }
    }
    return wrap(text);
  }

  // Animate only a real one-row advance. A provider rewrite or a large
  // burst replaces the visible window directly, never queuing old drafts.
  void UpdateSlide(const std::vector<Text>& next, int first, bool continuing) {
    if (continuing && first && Count() == kRows && next[first - 1] == rows_[0] &&
        next[first] == rows_[1]) {
      departing_ = rows_[0];
      advance_ = true;
    } else if (!continuing || rows_.empty() || next.empty() ||
               next[first] != rows_[0]) {
      ClearSlide();
    }
  }

  void ClearSlide() {
    slide_ = {};
    advance_ = false;
    departing_.clear();
  }

  int font_ = 15;
  int reserved_rows_ = 0;
  bool message_ = false;
  bool advance_ = false;
  bool clipped_ = false;
  Text source_;
  Text departing_;
  std::vector<Text> rows_;
  PillExpansion height_;
  PillExpansion extra_;
  PillExpansion gap_fade_;
  PillExpansion slide_;
};
