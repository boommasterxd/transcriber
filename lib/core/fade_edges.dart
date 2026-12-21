import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'theme/app_palette.dart';
import 'theme/app_theme.dart';

/// A scrolling column can occupy just part of a larger, tinted background.
/// Sample in that background's coordinates, even inside a second or third pane.
class FadeBackground extends InheritedWidget {
  const FadeBackground({
    super.key,
    required this.colorAt,
    required super.child,
  });

  final Color Function(Size, Offset)? colorAt;

  static CustomPainter? _painter(BuildContext context, bool top) {
    final surface = context
        .getElementForInheritedWidgetOfExactType<FadeBackground>();
    if (surface == null) return null;
    final background =
        context.dependOnInheritedElement(surface) as FadeBackground;
    final sample = background.colorAt;
    if (sample == null) return null;
    return _BackgroundFade(surface, context, sample, top);
  }

  @override
  bool updateShouldNotify(FadeBackground oldWidget) =>
      colorAt != oldWidget.colorAt;
}

/// A content-sized viewport that preserves Flutter's primary scroll behavior.
class FadingScrollView extends StatelessWidget {
  const FadingScrollView({
    super.key,
    required this.child,
    this.padding,
    this.primary,
    this.color,
    this.contentWidth,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final bool? primary;
  final Color? color;

  /// Limit the padded content while the viewport fills its parent horizontally.
  /// Leave unset for intrinsic surfaces such as popovers and floating controls.
  final double? contentWidth;

  @override
  Widget build(BuildContext context) => FadeEdges(
    color: color,
    child: SingleChildScrollView(
      primary: primary,
      padding: contentWidth == null ? padding : null,
      child: contentWidth == null
          ? child
          : Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: contentWidth!),
                child: Padding(
                  padding: padding ?? EdgeInsets.zero,
                  child: child,
                ),
              ),
            ),
    ),
  );
}

typedef ScrollContentBuilder = Widget Function(
  BuildContext context,
  ScrollController controller,
);

/// Fade only the edges with more content. Keep controls outside the viewport
/// and let all scroll notifications continue to the sheet and pagination logic.
class FadeEdges extends StatefulWidget {
  const FadeEdges({
    super.key,
    required Widget this.child,
    this.color,
    this.topHeight = 18,
    this.bottomHeight = 30,
  }) : builder = null;

  /// Provides a dedicated controller to panes that coordinate their offset.
  const FadeEdges.builder({
    super.key,
    required ScrollContentBuilder this.builder,
    this.topHeight = 18,
    this.bottomHeight = 30,
  }) : child = null,
       color = null;

  final Widget? child;
  final ScrollContentBuilder? builder;
  final double topHeight;
  final double bottomHeight;
  final Color? color;

  @override
  State<FadeEdges> createState() => _FadeEdgesState();
}

class _FadeEdgesState extends State<FadeEdges> {
  ScrollController? _controller;
  final _edges = ValueNotifier((top: false, bottom: false, limit: 0.0));

  @override
  void dispose() {
    _edges.dispose();
    _controller?.dispose();
    super.dispose();
  }

  bool _onScroll(Notification notification) {
    // Resizing can start a ballistic scroll during layout. Only consume
    // position updates and the final dimensions reported after layout.
    final metrics = switch (notification) {
      ScrollUpdateNotification(depth: 0, :final metrics) ||
      ScrollMetricsNotification(depth: 0, :final metrics) => metrics,
      _ => null,
    };
    if (metrics == null || metrics.axisDirection != AxisDirection.down) {
      return false;
    }
    _edges.value = (
      top: metrics.extentBefore > 1,
      bottom: metrics.extentAfter > 1,
      // Leave room to read the content in short viewports, e.g. the keyboard.
      limit: metrics.viewportDimension * .2,
    );
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<Notification>(
      onNotification: _onScroll,
      child: ValueListenableBuilder(
        valueListenable: _edges,
        child:
            widget.child ??
            widget.builder!(context, _controller ??= ScrollController()),
        builder: (_, edges, scrollable) => Stack(
          fit: StackFit.passthrough,
          children: [
            scrollable!,
            _Fade(
              visible: edges.top,
              height: widget.topHeight.clamp(0, edges.limit),
              color: widget.color,
              top: true,
            ),
            _Fade(
              visible: edges.bottom,
              height: widget.bottomHeight.clamp(0, edges.limit),
              color: widget.color,
              top: false,
            ),
          ],
        ),
      ),
    );
  }
}

class _Fade extends StatelessWidget {
  const _Fade({
    required this.visible,
    required this.height,
    required this.color,
    required this.top,
  });

  final bool visible;
  final double height;
  final Color? color;
  final bool top;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: top ? 0 : null,
      bottom: top ? null : 0,
      left: 0,
      right: 0,
      height: height,
      child: IgnorePointer(
        child: AnimatedOpacity(
          curve: AppMotion.fade,
          opacity: visible ? 1 : 0,
          duration: AppTheme.motion(context),
          child: _band(context),
        ),
      ),
    );
  }

  Widget _band(BuildContext context) {
    // Solid surfaces such as feature tips keep their own tint.
    final painter = color == null
        ? FadeBackground._painter(context, top)
        : null;
    if (painter != null) return CustomPaint(painter: painter);
    final tint = color ?? context.palette.bg;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: top ? Alignment.topCenter : Alignment.bottomCenter,
          end: top ? Alignment.bottomCenter : Alignment.topCenter,
          colors: [tint, tint.withValues(alpha: 0)],
        ),
      ),
    );
  }
}

/// Interpolate the background along the clipped edge and fade to transparent.
/// One narrow strip avoids an offscreen layer for the entire scrolling pane.
class _BackgroundFade extends CustomPainter {
  const _BackgroundFade(this.surface, this.edge, this.sample, this.top);

  final BuildContext surface;
  final BuildContext edge;
  final Color Function(Size, Offset) sample;
  final bool top;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final page = surface.findRenderObject()! as RenderBox;
    if (page.size.isEmpty) return;
    final box = edge.findRenderObject()! as RenderBox;
    final origin = box.localToGlobal(Offset.zero, ancestor: page);
    if (!origin.isFinite) return;
    final y = top ? 0.0 : size.height;
    // Interpolate between samples 16 logical pixels apart, capped for wide windows.
    final steps = (size.width / 16).ceil().clamp(2, 128);
    final points = <Offset>[];
    final colors = <Color>[];
    for (var i = 0; i <= steps; i++) {
      final x = size.width * i / steps;
      final point = Offset(x, y);
      final tint = sample(page.size, origin + point);
      points.add(point);
      points.add(Offset(x, size.height - y));
      colors.add(tint);
      colors.add(tint.withValues(alpha: 0));
    }
    final strip = ui.Vertices(
      ui.VertexMode.triangleStrip,
      points,
      colors: colors,
    );
    try {
      // Use the vertex colors as-is, without a second texture or shader.
      canvas.drawVertices(strip, BlendMode.dst, Paint());
    } finally {
      strip.dispose();
    }
  }

  @override
  bool shouldRepaint(_BackgroundFade oldDelegate) =>
      sample != oldDelegate.sample ||
      surface != oldDelegate.surface ||
      edge != oldDelegate.edge ||
      top != oldDelegate.top;
}
