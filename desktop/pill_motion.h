#pragma once

#include <algorithm>
#include <array>
#include <cmath>

// The shell and its hit region open around the signal. Only the ribbon
// changes shape. Buttons and text appear at their final size and position.
struct PillReveal {
  double span = 1.;
  double height = 1.;
  double details = 1.;
  double controls = 1.;
  double opacity = 1.;

  int InsetX(int width) const {
    return static_cast<int>(std::lround((1. - span) * (width - 56) * .5));
  }
  int InsetY(int bar) const {
    return static_cast<int>(std::lround((1. - height) * (bar - 18) * .5));
  }

  // Open from a centered signal. The left edge travels a little later
  // so the ribbon makes room as the timer and buttons appear on its right.
  double WaveEdge(double edge, double center, bool right) const {
    const double origin = center + (right ? 21. : -21.);
    const double progress = right ? span : .6 * span + .4 * details;
    return edge + (origin - edge) * (1. - progress);
  }

  double WaveHeight() const { return .5 + .5 * height; }

  // Centered dots fit from the first frame. A label needs the full width.
  double ProgressOpacity(double amount, bool labeled) const {
    return labeled ? amount * controls : amount;
  }
};

// Both hosts use monotonic seconds. Reverse in place on a quick restart.
class PillVisibility {
 public:
  void Set(bool visible, double now, bool reduced, bool compact) {
    Step(now);
    if (position_ == 0. || position_ == 1.) unfold_ = compact;
    visible_ = visible;
    if (reduced) position_ = visible ? 1. : 0.;
  }

  void Step(double now) {
    now = std::max(now, last_);
    const double elapsed = now - last_;
    last_ = now;
    const double duration = unfold_ ? .26 : .16;
    position_ = std::clamp(position_ + elapsed / (visible_ ? duration : -.12),
                           0., 1.);
  }

  PillReveal Frame() const {
    // Keep alerts, existing text and permission panels fully legible.
    if (!unfold_) return {1., 1., 1., 1., Ease(0., 1.)};
    const double remaining = 1. - Ease(0., .72);
    return {1. - remaining * remaining, Ease(0., .5), Ease(.35, .84),
            Ease(.52, 1.), Ease(0., .28)};
  }

  bool Moving() const { return position_ != (visible_ ? 1. : 0.); }

 private:
  double Ease(double start, double end) const {
    const auto t = std::clamp((position_ - start) / (end - start), 0., 1.);
    return t * t * (3. - 2. * t);
  }

  double last_ = 0;
  double position_ = 0;
  bool visible_ = false;
  bool unfold_ = false;
};

// One reversible, bounded track for the preview, controls and play symbol.
class PillExpansion {
 public:
  enum class Curve { kSmooth, kPreview };

  void Set(bool open, double now, bool reduced) {
    Move(open ? 1. : 0., now, reduced);
  }

  void Move(double target, double now, bool reduced,
            Curve curve = Curve::kSmooth, double delay = 0.) {
    Step(now);
    if (target != target_) {
      curve_ = curve;
      target_ = target;
      start_ = std::max(now, last_) + delay;
      from_ = amount_;
    }
    if (reduced) amount_ = target_;
  }

  void Step(double now) {
    if (!Moving()) return;
    // A cached frame timestamp can precede the latest input callback.
    now = std::max(now, last_);
    last_ = now;
    auto t = std::clamp((now - start_) / .2, 0., 1.);
    // Make room for a complete line early, then ease through the remaining
    // padding. Keep the same duration, smooth start and normal collapse.
    if (curve_ == Curve::kPreview && target_ > from_) {
      const auto rest = 1. - t;
      t = 1. - rest * rest * rest;
    }
    // Interpolate from the nearer endpoint. A reversal just short of the
    // last frame must never send a negative opacity to GTK or GDI+.
    const auto eased = std::clamp(t * t * (3. - 2. * t), 0., 1.);
    amount_ = eased < .5 ? from_ + (target_ - from_) * eased
                         : target_ + (from_ - target_) * (1. - eased);
  }

  bool Moving() const { return amount_ != target_; }
  double Amount() const { return amount_; }
  bool Target() const { return target_ > 0.; }

 private:
  Curve curve_ = Curve::kSmooth;
  double last_ = 0;
  double amount_ = 0;
  double from_ = 0;
  double start_ = 0;
  double target_ = 0;
};

// The waveform and the destination prompt share a monotonic clock.
class PillMotion {
 public:
  static constexpr double kPi = 3.141592653589793;

  void Reset() { *this = PillMotion{}; }

  // A new caption must never restart the microphone envelope or its phase.
  void ResetLine() { reveal_ = 1.; }

  // Reveal the destination prompt once. The remaining-time updates must
  // neither restart the transition nor keep a frame timer running.
  void Reveal(double now, bool reduced) {
    reveal_ = reduced ? 1. : 0.;
    reveal_start_ = now;
  }

  double RevealAmount() const { return reveal_ * reveal_ * (3. - 2. * reveal_); }

  void Step(double now, double volume, bool reduced, bool live) {
    now = std::max(now, last_);
    const auto dt = std::clamp(now - last_, 0., .05);
    last_ = now;
    if (reveal_ < 1.)
      reveal_ = reduced ? 1. : std::clamp((now - reveal_start_) / .2, 0., 1.);
    if (live) {
      // Match the compact Flutter ribbon. Freeze the last frame on pause.
      const double response = volume > level_ ? 32. : 14.;
      const double blend = 1. - std::exp(-response * dt);
      level_ = reduced ? kStillLevel : level_ + (volume - level_) * blend;
      if (!reduced && live_) phase_ = std::fmod(phase_ + dt, 3.6);
      const auto angle = -phase_ * (2. * kPi / 3.6);
      // Use the full control row for live audio. The outer contour stays
      // within 40.1% of this height on either side of the center line.
      const auto amplitude = reduced ? kStillAmplitude : 44. * level_;
      sine_ = amplitude * std::sin(angle);
      cosine_ = amplitude * std::cos(angle);
    }
    live_ = live;
  }

  bool Moving() const { return reveal_ < 1.; }

  double Dot(int index) const {
    const auto phase = std::fmod(last_ / 1.15 + 1. - index * .135, 1.);
    const auto pulse = std::sin(std::min(phase * 1.55, 1.) * kPi);
    return pulse * pulse;
  }

  static constexpr int kLayers = 14;
  static constexpr int kSamples = 96;

  double Wave(int point, int layer, bool active) const {
    static const auto mesh = Mesh();
    const auto& sample = mesh[layer][point];
    return active ? sample.a * cosine_ + sample.b * sine_
                  : 27 * sample.a;
  }

 private:
  struct Sample { double a, b; };
  using Contours = std::array<std::array<Sample, kSamples + 1>, kLayers>;

  // The angle addition terms are fixed for every frame and every DPI.
  // Keep the contour definition in sync with VoiceRibbon._mesh in Flutter.
  static Contours Mesh() {
    Contours mesh{};
    for (int line = 0; line < kLayers; ++line) {
      const auto depth = line / (kLayers - 1.);
      const auto strength = .14 + .22 * depth;
      for (int point = 1; point < kSamples; ++point) {
        const auto x = point / static_cast<double>(kSamples);
        const auto taper = std::pow(std::sin(kPi * x), 1.6);
        const auto crest = x * kPi * 3.8 - depth * 2.3;
        const auto fold = x * 23 + depth * 3;
        mesh[line][point] = {
            taper * (std::sin(crest) * strength + std::sin(fold) * .085),
            taper * (std::cos(crest) * strength + std::cos(fold) * .085)};
      }
    }
    return mesh;
  }

  static constexpr double kStillLevel = .67;
  static constexpr double kStillAmplitude = 34. * kStillLevel;
  bool live_ = false;
  double sine_ = 0;
  double cosine_ = kStillAmplitude;
  double last_ = 0;
  double phase_ = 0;
  double level_ = 0;
  double reveal_ = 1.;
  double reveal_start_ = 0.;
};
