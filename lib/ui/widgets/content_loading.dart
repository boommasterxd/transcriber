import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_palette.dart';
import 'motion.dart';

enum LoadingShape {
  settings(150, 2),
  models(177, 3);

  const LoadingShape(this.height, this.rows);
  final double height;
  final int rows;
}

/// Draw placeholders without building fake rows or exposing them to TalkBack.
class ContentLoading extends StatelessWidget {
  const ContentLoading({super.key, required this.label, required this.shape});

  final String label;
  final LoadingShape shape;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      liveRegion: true,
      label: label,
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          RepaintBoundary(
            child: MotionLoop(
              period: const Duration(milliseconds: 1850),
              builder: (time) => CustomPaint(
                painter: _PlaceholderPainter(palette, time, shape),
                size: Size(double.infinity, shape.height),
              ),
            ),
          ),
          const BusyDots(width: 32),
        ],
      ),
    );
  }
}

class _PlaceholderPainter extends CustomPainter {
  _PlaceholderPainter(this.palette, this.time, this.shape)
    : super(repaint: time);

  final AppPalette palette;
  final Animation<double> time;
  final LoadingShape shape;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    final models = shape == LoadingShape.models;
    final count = shape.rows;
    const inset = 12.0;
    final width = math.max(0.0, size.width - 92 - 2 * inset);
    const lengths = [.68, .84, .54, .74];
    for (var index = 0; index < count; index++) {
      final center = (index + .5) * size.height / count;
      final pulse = _pulse(index);
      paint.color = palette.accentSoft.withValues(alpha: pulse);
      if (!models) {
        canvas.drawCircle(Offset(inset + 22, center), 17, paint);
      }
      paint.color = palette.line.withValues(alpha: pulse);
      final x = models ? inset : 58 + inset;
      paintPlaceholderLine(
        canvas,
        paint,
        Offset(x, center - 13) & Size(width * lengths[index], 11),
      );
      paintPlaceholderLine(
        canvas,
        paint,
        Offset(x, center + 7) & Size(width * .43, 8),
      );
      paintPlaceholderLine(
        canvas,
        paint,
        Offset(size.width - 30 - inset, center - 5) & const Size(30, 10),
      );
    }
  }

  double _pulse(int index) =>
      .7 + .25 * math.sin((time.value - index * .12) * 2 * math.pi);

  @override
  bool shouldRepaint(_PlaceholderPainter old) =>
      shape != old.shape || palette != old.palette || time != old.time;
}

/// Use the same rounded placeholder stroke in list and settings skeletons.
void paintPlaceholderLine(Canvas canvas, Paint paint, Rect bounds) {
  canvas.drawRRect(
    RRect.fromRectAndRadius(bounds, const Radius.circular(8)),
    paint,
  );
}
