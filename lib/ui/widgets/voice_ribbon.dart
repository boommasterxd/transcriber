import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/color_utils.dart';
import 'motion.dart';

/// The contours are illustrative. Live input controls their amplitude, while
/// playback colors the elapsed part of a stationary track.
class VoiceRibbon extends StatelessWidget {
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

  const VoiceRibbon.track({super.key, required this.progress})
    : height = 48,
      phase = 0,
      level = null,
      moving = false,
      paused = false;

  final double height;
  final double phase;
  final bool moving;
  final bool paused;
  final Animation<double>? level;
  final Animation<double>? progress;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    Widget ribbon(Animation<double> clock, [double muted = 0]) => CustomPaint(
      size: Size(double.infinity, height),
      painter: _RibbonPainter(colors, this, clock, muted),
      willChange: moving || progress != null,
    );
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: level != null
            ? TweenAnimationBuilder<double>(
                duration: AppTheme.motion(context, 180),
                curve: Curves.easeInOut,
                tween: Tween(end: paused ? 1 : 0),
                builder: (_, muted, _) => MotionLoop(
                  period: const Duration(milliseconds: 3600),
                  enabled: moving,
                  builder: (clock) => ribbon(clock, muted),
                ),
              )
            : moving
            ? MotionLoop(
                period: const Duration(milliseconds: 5200),
                builder: ribbon,
              )
            : ribbon(kAlwaysDismissedAnimation),
      ),
    );
  }
}

class _RibbonPainter extends CustomPainter {
  _RibbonPainter(this.colors, this.ribbon, this.clock, this.muted)
    : super(repaint: Listenable.merge([clock, ribbon.level, ribbon.progress]));

  final AppPalette colors;
  final VoiceRibbon ribbon;
  final Animation<double> clock;
  final double muted;

  Size? _lastSize;
  Path? _stationary;
  final _brush = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final track = ribbon.progress != null;
    final resized = _lastSize != size;
    if (resized || track) {
      _lastSize = size;
      _brush.strokeWidth = size.height < 80 ? 1 : 1.15;
      _brush.shader = _gradient().createShader(Offset.zero & size);
    }
    if (!track || resized) {
      final path = _trace(size);
      if (track) _stationary = path;
      canvas.drawPath(path, _brush);
    } else {
      canvas.drawPath(_stationary!, _brush);
    }
  }

  Path _trace(Size size) {
    final compact = size.height < 80;
    final lines = compact ? _compactContours : _contours;
    final angle = (ribbon.phase - clock.value) * 2 * math.pi;
    final amplitude = (ribbon.level?.value ?? 1) * size.height;
    final sine = math.sin(angle) * amplitude;
    final cosine = math.cos(angle) * amplitude;
    final path = Path();
    final center = size.height / 2;
    final stride = size.width / _samples;
    for (final line in lines) {
      path.moveTo(0, center);
      for (var index = 0; index < _samples; index++) {
        final (a, b) = line[index];
        path.lineTo(stride * (index + 1), center + a * cosine + b * sine);
      }
    }
    return path;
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
    final light = mixSrgb(colors.accent, Colors.white, .6);
    final clear = accent.withValues(alpha: 0);
    final active = LinearGradient(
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
    if (muted == 0) return active;
    final quiet = LinearGradient(
      colors: [clear, colors.muted, colors.line2, clear],
    );
    return muted == 1 ? quiet : LinearGradient.lerp(active, quiet, muted)!;
  }

  @override
  bool shouldRepaint(_RibbonPainter old) =>
      old.colors != colors ||
      old.clock != clock ||
      old.ribbon.level != ribbon.level ||
      old.ribbon.phase != ribbon.phase ||
      old.muted != muted ||
      old.ribbon.progress != ribbon.progress;
}

// Cache two fixed meshes. Angle addition keeps powers and trigonometry out of
// the per-point paint loop, including while the microphone updates its meter.
const _samples = 64;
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
