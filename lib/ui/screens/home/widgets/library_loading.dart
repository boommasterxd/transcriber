import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../widgets/motion.dart';

/// Mirrors history row geometry without reserving or announcing fake notes.
class LibraryLoading extends StatelessWidget {
  const LibraryLoading({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      liveRegion: true,
      label: label,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppTheme.gutter,
          20,
          AppTheme.gutter,
          12,
        ),
        child: Column(
          children: [
            RepaintBoundary(
              child: MotionLoop(
                period: const Duration(milliseconds: 1850),
                builder: (time) => CustomPaint(
                  painter: _ListPainter(palette, time),
                  size: const Size(double.infinity, 310),
                ),
              ),
            ),
            const BusyDots(width: 34),
          ],
        ),
      ),
    );
  }
}

class _ListPainter extends CustomPainter {
  _ListPainter(this.palette, this.time) : super(repaint: time);

  final AppPalette palette;
  final Animation<double> time;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    const widths = [.68, .84, .54, .74];
    final space = math.max(0.0, size.width - 92);
    for (var index = 0; index < widths.length; index++) {
      final center = 34.0 + index * 75;
      final phase = time.value - index * .12;
      final pulse = .7 + .25 * math.sin(phase * 2 * math.pi);
      paint.color = palette.accentSoft.withValues(alpha: pulse);
      canvas.drawCircle(Offset(22, center), 22, paint);
      paint.color = palette.line.withValues(alpha: pulse);
      _line(canvas, paint, Offset(58, center - 15), space * widths[index], 12);
      _line(canvas, paint, Offset(58, center + 7), space * .43, 9);
      _line(canvas, paint, Offset(size.width - 30, center - 5), 30, 10);
    }
  }

  void _line(
    Canvas canvas,
    Paint paint,
    Offset origin,
    double width,
    double height,
  ) {
    final bounds = origin & Size(width, height);
    canvas.drawRRect(
      RRect.fromRectAndRadius(bounds, const Radius.circular(8)),
      paint,
    );
  }

  @override
  bool shouldRepaint(_ListPainter old) =>
      palette != old.palette || time != old.time;
}
