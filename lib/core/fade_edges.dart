import 'package:material_ui/material_ui.dart';

import 'theme/app_palette.dart';
import 'theme/app_theme.dart';

/// A content-sized viewport that preserves Flutter's primary scroll behavior.
class FadingScrollView extends StatelessWidget {
  const FadingScrollView({
    super.key,
    required this.child,
    this.padding,
    this.primary,
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final bool? primary;
  final Color? color;

  @override
  Widget build(BuildContext context) => FadeEdges(
    color: color,
    child: SingleChildScrollView(
      primary: primary,
      padding: padding,
      child: child,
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
    final color = widget.color ?? context.palette.bg;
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
              color: color,
              top: true,
            ),
            _Fade(
              visible: edges.bottom,
              height: widget.bottomHeight.clamp(0, edges.limit),
              color: color,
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
  final Color color;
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
          duration: AppTheme.motion(context, 180),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: top ? Alignment.topCenter : Alignment.bottomCenter,
                end: top ? Alignment.bottomCenter : Alignment.topCenter,
                colors: [color, color.withValues(alpha: 0)],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
