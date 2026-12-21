import 'package:material_ui/material_ui.dart';

/// One accent wash per palette, shared by pages, dialogs and modal sheets.
@immutable
class AppCanvas {
  AppCanvas(Color base, Color accent, double opacity) {
    Color blend(double weight) =>
        Color.alphaBlend(accent.withValues(alpha: opacity * weight), base);
    gradient = RadialGradient(
      center: _CanvasEllipse.center,
      radius: 0.68,
      transform: const _CanvasEllipse(),
      colors: [blend(1), blend(0.54), base],
      stops: const [0, 0.46, 1],
    );
    decoration = BoxDecoration(gradient: gradient);
  }

  late final RadialGradient gradient;
  late final BoxDecoration decoration;

  /// Sample the same ellipse in surface coordinates for fading scroll edges.
  Color colorAt(Size size, Offset point) {
    final offset = point - _CanvasEllipse.center.withinRect(Offset.zero & size);
    final unit = Offset(
      offset.dx / size.width,
      offset.dy / (size.height * _CanvasEllipse.heightFactor),
    );
    // The middle stop lies on the same ramp between the accent and the base.
    final t = (unit.distance / gradient.radius).clamp(0.0, 1.0);
    return Color.lerp(gradient.colors.first, gradient.colors.last, t)!;
  }
}

class _CanvasEllipse extends GradientTransform {
  const _CanvasEllipse();

  static const center = Alignment(0, -0.6);
  static const heightFactor = 0.8;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    if (bounds.isEmpty) return Matrix4.identity();
    final origin = center.withinRect(bounds);
    final x = bounds.width / bounds.shortestSide;
    final y = bounds.height * heightFactor / bounds.shortestSide;
    return Matrix4.diagonal3Values(x, y, 1)
      ..setTranslationRaw(origin.dx * (1 - x), origin.dy * (1 - y), 0);
  }
}
