import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_palette.dart';
import 'motion.dart';

enum LoadingShape {
  library(310),
  reader(300),
  settings(150),
  models(177),
  row(56);

  const LoadingShape(this.height);
  final double height;
}

/// Draw placeholders without building fake rows or exposing them to TalkBack.
class ContentLoading extends StatelessWidget {
  const ContentLoading({super.key, required this.label, required this.shape});

  final String label;
  final LoadingShape shape;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final compact =
        shape == LoadingShape.library &&
        MediaQuery.sizeOf(context).height < 440;
    final layout = compact ? LoadingShape.row : shape;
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
                painter: _PlaceholderPainter(palette, time, layout),
                size: Size(double.infinity, layout.height),
              ),
            ),
          ),
          if (shape != LoadingShape.row) const BusyDots(width: 32),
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
    if (shape == LoadingShape.reader) {
      _reader(canvas, size.width, paint);
      return;
    }
    final history = shape == LoadingShape.library;
    final models = shape == LoadingShape.models;
    final count = switch (shape) {
      LoadingShape.library => 4,
      LoadingShape.models => 3,
      LoadingShape.settings => 2,
      _ => 1,
    };
    final inset = history ? 0.0 : 12.0;
    final width = math.max(0.0, size.width - 92 - 2 * inset);
    const lengths = [.68, .84, .54, .74];
    for (var index = 0; index < count; index++) {
      final center = (index + .5) * size.height / count;
      final pulse = _pulse(index);
      paint.color = palette.accentSoft.withValues(alpha: pulse);
      if (!models) {
        canvas.drawCircle(Offset(inset + 22, center), history ? 22 : 17, paint);
      }
      paint.color = palette.line.withValues(alpha: pulse);
      final x = models ? inset : 58 + inset;
      _line(canvas, paint, Offset(x, center - 13), width * lengths[index], 11);
      _line(canvas, paint, Offset(x, center + 7), width * .43, 8);
      _line(canvas, paint, Offset(size.width - 30 - inset, center - 5), 30, 10);
    }
  }

  double _pulse(int index) =>
      .7 + .25 * math.sin((time.value - index * .12) * 2 * math.pi);

  void _reader(Canvas canvas, double width, Paint paint) {
    paint.color = palette.line.withValues(alpha: _pulse(0));
    _line(canvas, paint, const Offset(0, 10), width * .74, 22);
    _line(canvas, paint, const Offset(0, 49), width * .42, 10);
    paint.color = palette.accentSoft.withValues(alpha: _pulse(1));
    _line(canvas, paint, const Offset(0, 90), width * .34, 24);
    const lengths = [.95, .88, .53, .9, .74];
    for (var i = 0; i < lengths.length; i++) {
      paint.color = palette.line.withValues(alpha: _pulse(i + 2));
      final y = 142.0 + 26 * i + (i > 2 ? 19 : 0);
      _line(canvas, paint, Offset(0, y), width * lengths[i], 11);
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
  bool shouldRepaint(_PlaceholderPainter old) =>
      shape != old.shape || palette != old.palette || time != old.time;
}
