import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import 'motion.dart';
import 'voice_level.dart';

/// Live and recorded audio drive the height of illustrative contours.
/// During playback the horizontal shape stays fixed under the progress fill.
class VoiceRibbon extends StatelessWidget {
  static const compactHeight = 80.0;

  const VoiceRibbon({
    super.key,
    this.height = 120,
    this.phase = 0,
    this.moving = false,
  }) : level = null,
       progress = null,
       paused = false;

  const VoiceRibbon.live({
    super.key,
    required this.height,
    required this.level,
    required this.paused,
    bool stationary = false,
  }) : moving = !paused && !stationary,
       phase = 0,
       progress = null;

  const VoiceRibbon.track({super.key, required this.progress, this.level})
    : height = 48,
      phase = 0,
      moving = false,
      paused = false;

  final double height;
  final double phase;
  final bool moving;
  final bool paused;
  final ValueListenable<double>? level;
  final Animation<double>? progress;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    Widget ribbon(Animation<double> clock) => CustomPaint(
      size: Size(double.infinity, height),
      painter: _RibbonPainter(colors, this, clock),
    );
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: progress == null && (level != null || moving)
            ? MotionLoop(
                period: level == null
                    ? const Duration(milliseconds: 5200)
                    : AppMotion.liveWave,
                enabled: moving,
                builder: ribbon,
              )
            : ribbon(kAlwaysDismissedAnimation),
      ),
    );
  }
}

class _RibbonPainter extends CustomPainter {
  _RibbonPainter(this.colors, this.ribbon, this.clock)
    : super(repaint: Listenable.merge([clock, ribbon.level, ribbon.progress]));

  final AppPalette colors;
  final VoiceRibbon ribbon;
  final Animation<double> clock;
  final _path = Path();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  Size? _size;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final playback = ribbon.progress != null;
    final width = size.height < VoiceRibbon.compactHeight ? 1.0 : 1.15;
    // Live audio changes the contour, playback changes the gradient. Keep the
    // other half fixed until a resize or a new delegate (e.g. a theme change).
    if (_size != size) {
      _size = size;
      if (playback) {
        _trace(size, 1);
      } else {
        _stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = width
          ..shader = _gradient().createShader(Offset.zero & size);
      }
    }
    if (!playback) {
      _trace(size, ribbon.level?.value ?? 1);
      canvas.drawPath(_path, _stroke);
      return;
    }
    // Scale around the midline without rebuilding the mesh or changing layout.
    final gain = (ribbon.level?.value ?? 1.0).clamp(
      minimumVoiceAmplitude,
      compactVoicePeak,
    );
    // Keep the line legible in silence without widening the ends of the track.
    _stroke
      ..shader = _gradient().createShader(Offset.zero & size)
      ..strokeWidth = width / gain;
    canvas
      ..save()
      ..translate(0, size.height * (1 - gain) / 2)
      ..scale(1, gain)
      ..drawPath(_path, _stroke)
      ..restore();
  }

  void _trace(Size size, double gain) {
    final compact = size.height < VoiceRibbon.compactHeight;
    final lines = compact ? _compactContours : _contours;
    final angle = (ribbon.phase - clock.value) * 2 * math.pi;
    final amplitude = gain * size.height;
    final sine = math.sin(angle) * amplitude;
    final cosine = math.cos(angle) * amplitude;
    _path.reset();
    final center = size.height / 2;
    final stride = size.width / _samples;
    for (final line in lines) {
      _path.moveTo(0, center);
      for (var index = 0; index < _samples; index++) {
        final (a, b) = line[index];
        _path.lineTo(stride * (index + 1), center + a * cosine + b * sine);
      }
    }
  }

  LinearGradient _gradient() {
    final progress = ribbon.progress?.value;
    final accent = colors.action;
    if (progress != null) {
      return LinearGradient(
        colors: [accent, accent, colors.waveOff, colors.waveOff],
        stops: [0, progress, progress, 1],
      );
    }
    final light = colors.waveHighlight;
    final clear = accent.withValues(alpha: 0);
    if (ribbon.paused) {
      return LinearGradient(colors: [clear, colors.muted, colors.line2, clear]);
    }
    return LinearGradient(
      colors: [
        clear,
        light.withValues(alpha: .65),
        accent,
        colors.accent,
        light,
        clear,
      ],
      stops: const [0, .16, .34, .6, .8, 1],
    );
  }

  @override
  bool shouldRepaint(_RibbonPainter old) =>
      old.colors != colors ||
      old.clock != clock ||
      old.ribbon.level != ribbon.level ||
      old.ribbon.phase != ribbon.phase ||
      old.ribbon.paused != ribbon.paused ||
      old.ribbon.progress != ribbon.progress;
}

// Cache two fixed meshes. Angle addition keeps powers and trigonometry out of
// the per-point paint loop, including while the microphone updates its meter.
const _samples = 96;
final _contours = _mesh(26);
final _compactContours = _mesh(14);

List<List<(double, double)>> _mesh(int count) {
  return List.generate(count, (i) {
    final depth = i / (count - 1);
    return List.generate(_samples, (index) {
      final x = (index + 1) / _samples;
      final taper = math.pow(math.sin(math.pi * x), 1.6).toDouble();
      final crest = x * math.pi * 3.8 - depth * 2.3;
      final fold = x * 23 + depth * 3;
      final strength = .14 + .22 * depth;
      return (
        taper * (math.sin(crest) * strength + math.sin(fold) * .085),
        taper * (math.cos(crest) * strength + math.cos(fold) * .085),
      );
    }, growable: false);
  }, growable: false);
}
