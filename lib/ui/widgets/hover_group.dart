import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/hover_intent.dart';

/// One moving tint per collection. A pointer changes the preview only. The
/// selected item, focus ring, gesture arena and semantics stay with the row.
class HoverGroup extends StatefulWidget {
  const HoverGroup({required this.child, this.color, super.key});

  final Widget child;
  final Color? color;

  // Prefer one track across a page of preferences, including section breaks.
  static Widget section(BuildContext context, Widget child) =>
      context.dependOnInheritedWidgetOfExactType<_GroupScope>() == null
      ? HoverGroup(child: child)
      : child;

  static Color? ink(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_GroupScope>() == null
      ? null
      : Colors.transparent;

  @override
  State<HoverGroup> createState() => _HoverGroupState();
}

class _HoverGroupState extends State<HoverGroup> with TickerProviderStateMixin {
  late final _slide = AnimationController(
    vsync: this,
    duration: AppMotion.glide,
  );
  late final _fade = AnimationController(
    vsync: this,
    duration: AppMotion.hover,
  );
  late final _paint = _Highlight(_slide, _fade);
  _HoverTargetState? _active;
  bool _scrolling = false;
  bool _reduced = false;
  bool _scheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced =
        MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled;
    if (_reduced) {
      _slide.value = 1;
      _fade.value = _active == null ? 0 : 1;
    }
  }

  void enter(_HoverTargetState target) {
    _active = target;
    if (!_scrolling) _move(target, animate: !_reduced && !_fade.isDismissed);
  }

  void leave(_HoverTargetState target) {
    if (_active != target) return;
    _active = null;
    if (_reduced) {
      _fade.value = 0;
    } else {
      _fade.reverse();
    }
  }

  void _move(_HoverTargetState target, {required bool animate}) {
    final radius = target.widget.radius;
    if (radius == null) return;
    final box = target.context.findRenderObject() as RenderBox?;
    final group = context.findRenderObject();
    if (box == null || !box.attached || !box.hasSize || group == null) return;
    final origin = box.localToGlobal(Offset.zero, ancestor: group);
    if (!origin.isFinite) return;
    final rect = target.widget.inset.deflateRect(origin & box.size);
    final next = radius.toRRect(rect).scaleRadii();
    if (_paint.end != next || _fade.isDismissed) {
      _paint.begin = animate ? _paint.current : next;
      _paint.end = next;
      if (animate) {
        _slide.forward(from: 0);
      } else {
        _slide.value = 1;
      }
    }
    if (_reduced) {
      _fade.value = 1;
    } else if (!_fade.isCompleted) {
      _fade.forward();
    }
  }

  // Read an existing box after a real layout change, never on a motion tick.
  void refresh() {
    if (_active == null || _scheduled || _scrolling) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      final target = _active;
      if (!mounted || _scrolling || target == null || !target.mounted) return;
      _move(target, animate: false);
    });
  }

  bool _onScroll(ScrollNotification event) {
    if (event.depth != 0 || event.metrics.axis != Axis.vertical) return false;
    if (event is ScrollStartNotification) {
      _scrolling = true;
      _slide.stop();
      _fade.value = 0;
    } else if (event is ScrollEndNotification) {
      _scrolling = false;
      refresh();
    }
    return false;
  }

  @override
  void dispose() {
    _slide.dispose();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tint = widget.color ?? p.hoverTint;
    return _GroupScope(
      group: this,
      child: NotificationListener<SizeChangedLayoutNotification>(
        onNotification: (_) {
          refresh();
          return false;
        },
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: Stack(
            fit: StackFit.passthrough,
            clipBehavior: Clip.none,
            children: [
              SizeChangedLayoutNotifier(child: widget.child),
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _HighlightPainter(_paint, tint),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupScope extends InheritedWidget {
  const _GroupScope({required this.group, required super.child});
  final _HoverGroupState group;

  @override
  bool updateShouldNotify(_GroupScope oldWidget) => group != oldWidget.group;
}

class _Highlight {
  _Highlight(this.slide, this.fade);
  final Animation<double> slide;
  final Animation<double> fade;
  RRect begin = RRect.zero;
  RRect end = RRect.zero;

  RRect get current =>
      RRect.lerp(begin, end, AppMotion.enter.transform(slide.value))!;
}

class _HighlightPainter extends CustomPainter {
  _HighlightPainter(this.highlight, this.tint)
    : super(repaint: Listenable.merge([highlight.slide, highlight.fade]));

  final _Highlight highlight;
  final Color tint;

  @override
  void paint(Canvas canvas, Size size) {
    if (highlight.fade.isDismissed) return;
    // A small gap between adjacent controls should not flash on traversal.
    final opacity = const Interval(
      0,
      .75,
      curve: AppMotion.fade,
    ).transform(highlight.fade.value);
    canvas.clipRect(Offset.zero & size);
    canvas.drawRRect(
      highlight.current,
      Paint()..color = tint.withValues(alpha: tint.a * opacity),
    );
  }

  @override
  bool shouldRepaint(_HighlightPainter old) =>
      tint != old.tint || highlight != old.highlight;
}

/// Reuse the control's hit area without adding a recognizer or focus node.
class HoverTarget extends StatefulWidget {
  const HoverTarget({
    this.radius,
    required this.child,
    this.enabled = true,
    this.inset = EdgeInsets.zero,
    super.key,
  });

  HoverTarget.pill({required this.child, this.enabled = true, super.key})
    : radius = BorderRadius.circular(AppTheme.radiusPill),
      inset = EdgeInsets.zero;

  final BorderRadius? radius;
  final EdgeInsets inset;
  final bool enabled;
  final Widget child;

  @override
  State<HoverTarget> createState() => _HoverTargetState();
}

class _HoverTargetState extends State<HoverTarget> {
  _HoverGroupState? _group;
  final _hovered = ValueNotifier(false);
  bool _inside = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final group = context
        .dependOnInheritedWidgetOfExactType<_GroupScope>()
        ?.group;
    if (_group == group) return;
    _group?.leave(this);
    _group = group;
    if (_hovered.value && widget.radius != null) _refreshGroup();
  }

  @override
  void didUpdateWidget(HoverTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_inside) return;
    _hovered.value = widget.enabled;
    if (!widget.enabled || widget.radius == null) {
      _group?.leave(this);
    } else if (!oldWidget.enabled || oldWidget.radius == null) {
      _refreshGroup();
    } else if (oldWidget.radius != widget.radius ||
        oldWidget.inset != widget.inset) {
      _group?.refresh();
    }
  }

  void _refreshGroup() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _hovered.value && widget.radius != null) {
        _group?.enter(this);
      }
    });
  }

  void _hover(bool inside) {
    if (_inside == inside) return;
    _inside = inside;
    _hovered.value = inside && widget.enabled;
    if (_hovered.value && widget.radius != null) {
      _group?.enter(this);
    } else {
      _group?.leave(this);
    }
  }

  @override
  void deactivate() {
    _hover(false);
    super.deactivate();
  }

  @override
  void dispose() {
    _hovered.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    opaque: false,
    onEnter: (event) {
      if (event.kind != PointerDeviceKind.touch) _hover(true);
    },
    onExit: (_) => _hover(false),
    child: HoverIntent(hovered: _hovered, child: widget.child),
  );
}
