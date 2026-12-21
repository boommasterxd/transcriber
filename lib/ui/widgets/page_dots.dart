import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';

/// A fixed footprint keeps neighbouring buttons still. A swipe drives the
/// capsule directly, including when the user reverses or abandons the swipe.
class PageDots extends StatelessWidget {
  const PageDots.setup({
    super.key,
    required this.index,
    required this.count,
    this.pages,
  }) : _tips = false;

  const PageDots.tips({
    super.key,
    required this.index,
    required this.count,
    required PageController this.pages,
  }) : _tips = true;

  final int index;
  final int count;
  final PageController? pages;
  final bool _tips;

  @override
  Widget build(BuildContext context) {
    final style = _tips ? _DotStyle.tips : _DotStyle.setup;
    final palette = context.palette;
    Widget dots(double position) => CustomPaint(
      size: Size(style.width(count), style.height),
      painter: _DotsPainter(
        style: style,
        count: count,
        fallback: position,
        pages: pages,
        rtl: Directionality.of(context) == TextDirection.rtl,
        colors: _tips
            ? (active: palette.accentDeep, idle: palette.muted)
            : (active: palette.action, idle: palette.line2),
      ),
    );

    return RepaintBoundary(
      child: pages != null || MediaQuery.disableAnimationsOf(context)
          ? dots(index.toDouble())
          : TweenAnimationBuilder<double>(
              tween: Tween(end: index.toDouble()),
              curve: AppMotion.travel,
              duration: AppMotion.selection,
              builder: (_, position, _) => dots(position),
            ),
    );
  }
}

enum _DotStyle {
  setup(8, 8, 26, 6),
  tips(4.5, 5, 12, 4);

  const _DotStyle(this.dot, this.height, this.capsule, this.gap);
  final double dot;
  final double height;
  final double capsule;
  final double gap;

  double get stride => dot + gap;
  double width(int count) => capsule + (count - 1) * stride;
}

class _DotsPainter extends CustomPainter {
  _DotsPainter({
    required this.style,
    required this.count,
    required this.fallback,
    required this.pages,
    required this.rtl,
    required this.colors,
  }) : super(repaint: pages);

  final _DotStyle style;
  final int count;
  final double fallback;
  final PageController? pages;
  final bool rtl;
  final ({Color active, Color idle}) colors;

  double get _position {
    final controller = pages;
    if (controller == null || controller.positions.length != 1) return fallback;
    final page = controller.page;
    if (page == null) return fallback;
    // The tips deck paints the front card last, in reverse page order.
    final value = style == _DotStyle.tips ? count - 1 - page : page;
    return value.clamp(0.0, count - 1.0);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final position = _position;
    final brush = Paint();
    final radius = Radius.circular(style.height / 2);
    final origin = (size.width - style.width(count)) / 2;
    void draw(double x, double width, double height, Color color) {
      final left = rtl ? size.width - x - width : x;
      final rect = Rect.fromLTWH(
        left,
        (size.height - height) / 2,
        width,
        height,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, radius),
        brush..color = color,
      );
    }

    for (var i = 0; i < count; i++) {
      final scale = (position - i).abs().clamp(0.0, 1.0);
      if (scale == 0) continue;
      final after = i > position;
      final offset = after ? style.capsule - style.dot : 0.0;
      final x = origin + i * style.stride + offset;
      draw(
        x + style.dot * (1 - scale) / 2,
        style.dot * scale,
        style.height * scale,
        !after && style == _DotStyle.setup ? colors.active : colors.idle,
      );
    }
    draw(
      origin + position * style.stride,
      style.capsule,
      style.height,
      colors.active,
    );
  }

  @override
  bool shouldRepaint(_DotsPainter old) =>
      style != old.style ||
      count != old.count ||
      fallback != old.fallback ||
      pages != old.pages ||
      rtl != old.rtl ||
      colors != old.colors;
}
