import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';

/// Keep large headings legible on narrow panes without constraining body text.
class ScreenTitle extends StatelessWidget {
  const ScreenTitle(this.title, {super.key, this.large = false});
  final String title;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final preferred = large ? type.headlineLarge : type.headlineMedium;
    final scaled = MediaQuery.textScalerOf(context).scale(large ? 34 : 28);
    return Semantics(
      header: true,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final style = bounds.maxWidth < scaled * 6.2
              ? type.titleLarge
              : preferred;
          return Text(title, style: style);
        },
      ),
    );
  }
}

/// A quiet group for related controls, with no elevation over the canvas.
class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.padding,
    this.radius = AppTheme.radiusCard,
    this.clip = false,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final bool clip;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: padding,
      clipBehavior: clip ? Clip.antiAlias : Clip.none,
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: child,
    );
  }
}

/// A section heading in the same reading order as its contents.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.padding, this.headingLevel});
  final int? headingLevel;

  final String text;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding ?? const EdgeInsets.fromLTRB(4, 24, 4, 10),
      child: Semantics(
        container: true,
        header: true,
        headingLevel: headingLevel,
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      ),
    );
  }
}

/// Overlays soft top/bottom gradient fades (in the background color) over a
/// scrollable, but only on edges that can actually be scrolled toward. The top
/// fade appears once content is scrolled down, the bottom fade hides at the end.
///
/// The scrollable is created by [builder] using the provided [ScrollController]
/// so the fades stay in sync with real scroll metrics.
/// Enable [shrinkWrap] for a scrollable that determines its own viewport height.
class FadeEdges extends StatefulWidget {
  const FadeEdges({
    super.key,
    required this.builder,
    this.topHeight = 18,
    this.bottomHeight = 30,
    this.color,
    this.shrinkWrap = false,
  });

  final Widget Function(BuildContext context, ScrollController controller)
  builder;
  final double topHeight;
  final double bottomHeight;
  final Color? color;
  final bool shrinkWrap;

  @override
  State<FadeEdges> createState() => _FadeEdgesState();
}

class _FadeEdgesState extends State<FadeEdges> {
  final ScrollController _controller = ScrollController();
  final _edges = ValueNotifier((top: false, bottom: false));
  bool _scheduled = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_update);
    _scheduleUpdate();
  }

  @override
  void dispose() {
    _edges.dispose();
    _controller.removeListener(_update);
    _controller.dispose();
    super.dispose();
  }

  void _scheduleUpdate() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      _update();
    });
  }

  void _update() {
    if (!mounted ||
        !_controller.hasClients ||
        !_controller.position.hasContentDimensions) {
      return;
    }
    final position = _controller.position;
    _edges.value = (
      top: position.extentBefore > 1,
      bottom: position.extentAfter > 1,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.color ?? context.palette.bg;
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) {
        if (notification.depth == 0) _scheduleUpdate();
        return false;
      },
      child: ValueListenableBuilder(
        valueListenable: _edges,
        child: widget.builder(context, _controller),
        builder: (_, edges, scrollable) => Stack(
          children: [
            if (widget.shrinkWrap)
              scrollable!
            else
              Positioned.fill(child: scrollable!),
            _Fade(
              visible: edges.top,
              height: widget.topHeight,
              color: c,
              top: true,
            ),
            _Fade(
              visible: edges.bottom,
              height: widget.bottomHeight,
              color: c,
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
