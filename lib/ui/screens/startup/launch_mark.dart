import 'dart:math' as math;
import 'dart:ui' as ui show Gradient;

import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_accent.dart';
import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_theme.dart';
import '../../widgets/motion.dart';

/// Continues the Android splash artwork while the main app loads.
class LaunchMark extends StatelessWidget {
  const LaunchMark({super.key});

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(
      AppLanguage.fromCode(
        View.of(context).platformDispatcher.locale.languageCode,
      ),
    );
    final colors = AppPalette.from(
      MediaQuery.platformBrightnessOf(context),
      AppAccent.blue,
    );
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Semantics(
        label: '${strings.appName}, ${strings.loading}',
        liveRegion: true,
        excludeSemantics: true,
        child: ColoredBox(
          color: colors.bg,
          child: Stack(
            alignment: Alignment.center,
            fit: StackFit.expand,
            children: [
              Center(
                child: RepaintBoundary(
                  child: MotionLoop(
                    period: const Duration(milliseconds: 1440),
                    builder: (time) => CustomPaint(
                      size: const Size.square(288),
                      painter: _WavePainter(time),
                    ),
                  ),
                ),
              ),
              _wordmark(context, strings.appName, colors.ink),
            ],
          ),
        ),
      ),
    );
  }

  Widget _wordmark(BuildContext context, String name, Color ink) {
    return Align(
      alignment: Alignment.center,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Transform.translate(
          offset: Offset(
            0,
            math.min(94, MediaQuery.sizeOf(context).height * .32),
          ),
          child: TweenAnimationBuilder<double>(
            duration: AppTheme.motion(context, 480),
            curve: const Interval(.24, 1, curve: Curves.easeOutCubic),
            tween: Tween(begin: 0, end: 1),
            builder: (_, value, child) => Opacity(
              opacity: value,
              child: Transform.translate(
                offset: Offset(0, 6 * (1 - value)),
                child: child,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                name,
                style: TextStyle(
                  inherit: false,
                  color: ink,
                  fontFamily: AppTheme.fontFamily,
                  fontSize: 27,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.9,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// Coordinates match launch_wave.xml and launch_motion.xml in a 108-unit viewport.
class _WavePainter extends CustomPainter {
  _WavePainter(this.time) : super(repaint: time);

  final Animation<double> time;
  static const _center = Offset(54, 54);
  static final _glow = Paint()
    ..shader = const RadialGradient(
      colors: [Color(0x243B98FF), Color(0x113B98FF), Color(0x003B98FF)],
    ).createShader(Rect.fromCircle(center: _center, radius: 36));
  static final _folds = [
    _Fold(
      const Offset(33, 40),
      const Offset(70, 69),
      const [Color(0xB868CAFF), Color(0x55358AFF), Color(0xC12A64F2)],
      const [
        (32, 54, 33, 41, 42, 41),
        (51, 41, 57, 63, 66, 63),
        (74, 63, 76, 54, 85, 54),
        (74, 56, 75, 69, 65, 69),
        (54, 69, 48, 51, 41, 51),
        (35, 51, 32, 57, 23, 54),
      ],
      const [
        (32, 54, 36, 34, 46, 34),
        (57, 34, 61, 58, 69, 58),
        (76, 58, 76, 54, 85, 54),
        (74, 56, 77, 63, 68, 63),
        (57, 63, 52, 46, 46, 46),
        (39, 46, 34, 57, 23, 54),
      ],
    ),
    _Fold(
      const Offset(36, 71),
      const Offset(68, 33),
      const [Color(0xFF294ACD), Color(0xFF2278FA), Color(0xFF48C9FF)],
      const [
        (31, 55, 33, 62, 41, 62),
        (50, 62, 51, 34, 63, 34),
        (74, 34, 73, 52, 85, 54),
        (74, 58, 70, 47, 64, 47),
        (56, 47, 54, 73, 43, 73),
        (32, 73, 33, 56, 23, 54),
      ],
      const [
        (33, 56, 37, 66, 47, 66),
        (57, 66, 57, 41, 67, 41),
        (77, 41, 75, 53, 85, 54),
        (76, 57, 73, 50, 68, 50),
        (61, 50, 61, 76, 48, 76),
        (36, 76, 35, 57, 23, 54),
      ],
    ),
    _Fold(
      const Offset(30, 57),
      const Offset(65, 56),
      const [Color(0x1AFFFFFF), Color(0xABEDFFFF), Color(0x47FFFFFF)],
      const [
        (32, 55, 34, 65, 42, 65),
        (54, 65, 53, 36, 63, 34),
        (52, 34, 51, 62, 41, 62),
        (34, 62, 33, 54, 23, 54),
      ],
      const [
        (33, 56, 37, 70, 47, 70),
        (59, 70, 59, 44, 67, 41),
        (57, 41, 57, 66, 47, 66),
        (37, 66, 33, 56, 23, 54),
      ],
    ),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 108;
    final t = .5 - .5 * math.cos(time.value * 2 * math.pi);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    canvas.translate(-54, -54);
    canvas.drawCircle(_center, 36, _glow);
    for (final fold in _folds) {
      fold.draw(canvas, t);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WavePainter oldDelegate) => oldDelegate.time != time;
}

typedef _Cubic = (double, double, double, double, double, double);

class _Fold {
  _Fold(Offset start, Offset end, List<Color> colors, this.from, this.to)
    : brush = Paint()
        ..shader = ui.Gradient.linear(start, end, colors, const [0, .5, 1]);

  final Paint brush;
  final List<_Cubic> from;
  final List<_Cubic> to;

  void draw(Canvas canvas, double phase) {
    final path = Path()..moveTo(23, 54);
    double mix(double a, double b) => a + (b - a) * phase;
    for (var i = 0; i < from.length; i++) {
      final a = from[i];
      final b = to[i];
      path.cubicTo(
        mix(a.$1, b.$1),
        mix(a.$2, b.$2),
        mix(a.$3, b.$3),
        mix(a.$4, b.$4),
        mix(a.$5, b.$5),
        mix(a.$6, b.$6),
      );
    }
    canvas.drawPath(path..close(), brush);
  }
}
