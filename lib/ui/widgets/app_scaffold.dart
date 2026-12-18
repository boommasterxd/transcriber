import 'package:material_ui/material_ui.dart';

import '../../core/fade_edges.dart';
import '../../core/platform.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';

/// One opaque canvas per page. The transparent share host stays outside it.
class AppScaffold extends StatelessWidget {
  const AppScaffold({super.key, required this.body, this.appBar});

  final Widget body;
  final PreferredSizeWidget? appBar;

  @override
  Widget build(BuildContext context) {
    final light = accentLight(context);
    return Scaffold(
      appBar: appBar,
      body: SizedBox.expand(
        child: canvasFades(
          context,
          light,
          child: DecoratedBox(
            decoration: BoxDecoration(gradient: light),
            child: body,
          ),
        ),
      ),
    );
  }
}

/// Keep the same widget tree when a window crosses the tablet breakpoint.
Widget canvasFades(
  BuildContext context,
  RadialGradient? light, {
  required Widget child,
}) {
  final size = MediaQuery.sizeOf(context);
  final wide = isDesktop || size.width >= AppTheme.tabletMinWidth;
  return FadeBackground(
    colorAt: wide && light != null && !MediaQuery.highContrastOf(context)
        ? (bounds, point) => _CanvasEllipse.colorAt(light, bounds, point)
        : null,
    child: child,
  );
}

/// The upper fifth catches the accent. The edges return to pure white or black.
RadialGradient accentLight(BuildContext context) {
  final palette = context.palette;
  final alpha = MediaQuery.highContrastOf(context)
      ? 0.0
      : palette.isDark
      ? 0.14
      : 0.075;
  Color blend(double weight) => Color.alphaBlend(
    palette.accent.withValues(alpha: alpha * weight),
    palette.bg,
  );
  return RadialGradient(
    center: _CanvasEllipse.center,
    radius: 0.68,
    transform: const _CanvasEllipse(),
    colors: [blend(1), blend(0.54), palette.bg],
    stops: const [0, 0.46, 1],
  );
}

class _CanvasEllipse extends GradientTransform {
  const _CanvasEllipse();

  static const center = Alignment(0, -0.6);
  static const _heightFactor = 0.8;

  static Color colorAt(RadialGradient light, Size size, Offset point) {
    final offset = point - center.withinRect(Offset.zero & size);
    final unit = Offset(
      offset.dx / size.width,
      offset.dy / (size.height * _heightFactor),
    );
    // The middle stop lies on the same ramp between the accent and the base.
    final t = (unit.distance / light.radius).clamp(0.0, 1.0);
    return Color.lerp(light.colors.first, light.colors.last, t)!;
  }

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    if (bounds.isEmpty) return Matrix4.identity();
    final origin = center.withinRect(bounds);
    final x = bounds.width / bounds.shortestSide;
    final y = bounds.height * _heightFactor / bounds.shortestSide;
    return Matrix4.diagonal3Values(x, y, 1)
      ..setTranslationRaw(origin.dx * (1 - x), origin.dy * (1 - y), 0);
  }
}
