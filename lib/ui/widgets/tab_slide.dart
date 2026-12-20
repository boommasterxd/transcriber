import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'motion_transition.dart';

/// Slide just the contents below a selector. A null index means there is no
/// choice, e.g. while a summary is being generated or both panes are visible.
class TabSlide extends StatefulWidget {
  const TabSlide({
    super.key,
    required this.index,
    required this.child,
    this.paneWidth,
  }) : _sliver = false;

  const TabSlide.sliver({super.key, required this.index, required this.child})
    : _sliver = true,
      paneWidth = null;

  final int? index;
  final double? paneWidth;
  final Widget child;
  final bool _sliver;

  @override
  State<TabSlide> createState() => _TabSlideState();
}

class _TabSlideState extends State<TabSlide>
    with SingleTickerProviderStateMixin {
  late final _x = AnimationController(vsync: this, lowerBound: -1, value: 0);
  TabSlide? _previous;
  int _direction = 1;
  bool _reduced = false;
  Key _slot = UniqueKey();
  Key? _leavingSlot;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    if (_reduced) _settle();
  }

  void _settle() {
    _previous = null;
    _x.value = 0;
  }

  @override
  void didUpdateWidget(TabSlide oldWidget) {
    super.didUpdateWidget(oldWidget);
    final from = oldWidget.index;
    final to = widget.index;
    if (from == to) return;
    if (_reduced || from == null || to == null) {
      _settle();
      return;
    }
    // Reverse from the currently painted position on a quick return tap.
    final reversing = _previous?.index == to;
    final start = _x.value - _direction;
    final incoming = reversing ? _leavingSlot! : UniqueKey();
    _leavingSlot = _slot;
    _slot = incoming;
    _previous = oldWidget;
    _direction = to.compareTo(from);
    _x.value = reversing ? start : _direction.toDouble();
    _x
        .animateTo(
          0,
          duration: AppMotion.selection * _x.value.abs(),
          curve: AppMotion.travel,
        )
        .then((_) {
          if (mounted && _x.value == 0 && _previous != null) {
            setState(() => _previous = null);
          }
        });
  }

  @override
  void dispose() {
    _x.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final old = _previous;
    final pages = [
      if (old != null) _page(old.child, true),
      _page(widget.child, false),
    ];
    return AnimatedBuilder(
      animation: _x,
      builder: (_, _) {
        final sign = rtl ? -1 : 1;
        final dx = sign * _x.value;
        final exit = dx - sign * _direction;
        if (widget._sliver) {
          return _SlidingSlivers(dx, exit, pages);
        }
        return Stack(
          clipBehavior: Clip.none,
          children: [
            if (old != null) _box(pages.first, exit),
            _box(pages.last, dx),
          ],
        );
      },
    );
  }

  Widget _page(Widget child, bool leaving) {
    final key = leaving ? _leavingSlot : _slot;
    if (!widget._sliver) {
      return KeyedSubtree(key: key, child: motionContent(leaving, child));
    }
    return ExcludeFocus(
      key: key,
      excluding: leaving,
      child: TickerMode(
        enabled: !leaving,
        child: SliverIgnorePointer(ignoring: leaving, sliver: child),
      ),
    );
  }

  Widget _box(Widget page, double x) => Transform.translate(
    key: page.key,
    offset: Offset(x * (widget.paneWidth ?? MediaQuery.widthOf(context)), 0),
    child: RepaintBoundary(child: page),
  );
}

class _SlidingSlivers extends MultiChildRenderObjectWidget {
  const _SlidingSlivers(this.dx, this.exit, List<Widget> pages)
    : super(children: pages);

  final double dx;
  final double exit;

  @override
  _TabViewport createRenderObject(BuildContext context) => _TabViewport();

  @override
  void updateRenderObject(BuildContext context, _TabViewport renderObject) {
    renderObject.setOffsets(dx, exit);
  }
}

/// Both pages keep the full pane width and lazy viewport. Move their paint
/// offsets only, without laying out long transcripts on every animation tick.
class _TabViewport extends RenderSliverCrossAxisGroup {
  double _dx = 0;
  double _exit = 0;
  SliverConstraints? _lastConstraints;
  SliverConstraints? _leavingConstraints;
  RenderSliver? _active;

  void setOffsets(double dx, double exit) {
    _dx = dx;
    _exit = exit;
    markNeedsPaint();
  }

  @override
  void performLayout() {
    final current = lastChild!;
    final old = firstChild!;
    if (current != _active) {
      _leavingConstraints = _lastConstraints;
      _active = current;
    }
    _lastConstraints = constraints;
    current.layout(constraints, parentUsesSize: true);
    geometry = current.geometry;
    if (old == current || geometry!.scrollOffsetCorrection != null) return;
    // A pinned reader resets the new document to its beginning. Keep the
    // departing paragraphs where they were when the user selected the tab.
    final previous = _leavingConstraints;
    old.layout(
      previous != null &&
              previous.crossAxisExtent == constraints.crossAxisExtent &&
              previous.remainingPaintExtent == constraints.remainingPaintExtent
          ? previous
          : constraints,
      parentUsesSize: true,
    );
    if (old.geometry!.paintExtent > geometry!.paintExtent) {
      geometry = old.geometry;
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    _place(firstChild!, _exit);
    _place(lastChild!, _dx);
    super.paint(context, offset);
  }

  void _place(RenderSliver child, double fraction) {
    final data = child.parentData! as SliverPhysicalParentData;
    data.paintOffset = Offset(constraints.crossAxisExtent * fraction, 0);
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    visitor(lastChild!);
  }
}
