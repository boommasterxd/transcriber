import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../widgets/app_scaffold.dart';
import '../../../widgets/motion_transition.dart';

/// The button stays under the finger. The sheet and its contents share a
/// vertical track, so the top edge never wipes through the timer or title.
class RecordSheet extends StatelessWidget {
  const RecordSheet({
    required this.progress,
    required this.start,
    required this.header,
    required this.body,
    required this.dock,
    super.key,
  });

  final Animation<double> progress;
  final Rect start;
  final Widget header;
  final Widget body;
  final Widget dock;

  @override
  Widget build(BuildContext context) {
    final lift = progress.drive(CurveTween(curve: AppMotion.travel));
    final surface = _SheetSurface(
      start,
      lift,
      accentLight(context),
      context.palette,
    );
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: canvasFades(
        context,
        surface.gradient,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(child: CustomPaint(painter: surface)),
            SafeArea(
              child: Column(
                children: [
                  Expanded(
                    child: ClipRect(
                      child: SlideTransition(
                        position: lift.drive(
                          Tween(begin: const Offset(0, 1), end: Offset.zero),
                        ),
                        child: _sheetContent(),
                      ),
                    ),
                  ),
                  dock,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sheetContent() {
    // Let the waveform clear the dock before it becomes visible.
    Widget reveal(Widget child, double from) {
      final opacity = progress.drive(
        CurveTween(curve: Interval(from, from + .35, curve: AppMotion.fade)),
      );
      return MotionInteractionGate(
        opacity: opacity,
        child: FadeTransition(
          opacity: opacity,
          child: RepaintBoundary(child: child),
        ),
      );
    }

    return Column(
      children: [
        reveal(header, .25),
        Expanded(child: reveal(body, .46)),
      ],
    );
  }
}

/// The surface changes shape in paint only. The content is laid out at its
/// final width throughout, including when a held pointer becomes a route.
class _SheetSurface extends CustomPainter {
  _SheetSurface(this.start, this.lift, this.gradient, this.palette)
    : super(repaint: lift);

  final Rect start;
  final Animation<double> lift;
  final RadialGradient gradient;
  final AppPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final t = lift.value;
    final spread = const Interval(0, .56, curve: AppMotion.enter).transform(t);
    final top = start.top * (1 - t);
    final bounds = Rect.fromLTRB(
      start.left * (1 - spread),
      top,
      lerpDouble(start.right, size.width, spread)!,
      lerpDouble(start.bottom, size.height, spread)!,
    );
    final corner =
        (start.height / 2 + 7 * spread) *
        (1 - const Interval(.88, 1, curve: AppMotion.fade).transform(t));
    final sheet = RRect.fromRectAndRadius(bounds, Radius.circular(corner));
    final paint = Paint();
    if (t > 0 && t < 1) {
      paint.color = Colors.black.withValues(alpha: .18 * spread);
      canvas.drawRect(Offset.zero & size, paint);
    }
    paint
      ..color = Colors.white
      ..shader = gradient.createShader(Offset(0, top) & size);
    canvas.drawRRect(sheet, paint);
    if (t < 1) {
      paint
        ..shader = null
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = palette.ink.withValues(alpha: .18 * (1 - t));
      canvas.drawRRect(sheet, paint);
    }
  }

  @override
  bool shouldRepaint(_SheetSurface old) =>
      old.start != start ||
      old.lift != lift ||
      old.gradient != gradient ||
      old.palette != palette;
}
