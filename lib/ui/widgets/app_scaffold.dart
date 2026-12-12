import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_palette.dart';

/// One opaque canvas per page. The transparent share host stays outside it.
class AppScaffold extends StatelessWidget {
  const AppScaffold({super.key, required this.body, this.appBar});

  final Widget body;
  final PreferredSizeWidget? appBar;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: appBar,
    body: SizedBox.expand(
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: accentLight(context)),
        child: body,
      ),
    ),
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

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    if (bounds.isEmpty) return Matrix4.identity();
    final origin = center.withinRect(bounds);
    final x = bounds.width / bounds.shortestSide;
    final y = bounds.height * 0.8 / bounds.shortestSide;
    return Matrix4.diagonal3Values(x, y, 1)
      ..setTranslationRaw(origin.dx * (1 - x), origin.dy * (1 - y), 0);
  }
}
