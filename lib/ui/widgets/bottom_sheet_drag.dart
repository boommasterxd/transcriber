import 'package:material_ui/material_ui.dart';

/// Give a downward drag to the sheet only if it began at the top. A fling
/// back to the first row must never turn into a dismissal.
class BottomSheetDrag extends StatefulWidget {
  const BottomSheetDrag({super.key, required this.child});

  final Widget child;

  @override
  State<BottomSheetDrag> createState() => _BottomSheetDragState();
}

class _BottomSheetDragState extends State<BottomSheetDrag> {
  DragStartDetails? _start;
  BottomSheet? _dragging;

  bool _onScroll(ScrollNotification event) {
    if (event.depth != 0 || event.metrics.axisDirection != AxisDirection.down) {
      return false;
    }
    if (event is ScrollStartNotification) {
      _start = event.metrics.extentBefore == 0 ? event.dragDetails : null;
    } else if (event is ScrollEndNotification) {
      _end(event.dragDetails);
    }
    return false;
  }

  double _move(double delta) {
    final start = _start;
    if (start == null || delta == 0) return delta;
    if (_dragging == null) {
      if (delta < 0) {
        _start = null;
        return delta;
      }
      final sheet = context.findAncestorWidgetOfExactType<BottomSheet>()!;
      if (ModalRoute.isCurrentOf(context) != true) return delta;
      _dragging = sheet;
      sheet.onDragStart?.call(start);
    }
    final controller = _dragging!.animationController!;
    if (controller.status != AnimationStatus.reverse) {
      controller.value -= delta / context.size!.height;
    }
    return 0;
  }

  void _end(DragEndDetails? details) {
    final sheet = _dragging;
    _start = null;
    _dragging = null;
    if (sheet == null || !mounted) return;
    final controller = sheet.animationController!;
    final route = ModalRoute.of(context)!;
    if (!route.isCurrent) return;
    final dismiss =
        details != null &&
        (details.velocity.pixelsPerSecond.dy > 700 || controller.value < .5);
    final close = dismiss && route.popDisposition == RoutePopDisposition.pop;
    sheet.onDragEnd?.call(details ?? DragEndDetails(), isClosing: close);
    if (!close) controller.forward();
    if (dismiss) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final behavior = ScrollConfiguration.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onVerticalDragStart: (details) => _start = details,
      onVerticalDragUpdate: (details) => _move(details.delta.dy),
      onVerticalDragEnd: _end,
      onVerticalDragCancel: () => _end(null),
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: ScrollConfiguration(
          behavior: behavior.copyWith(
            overscroll: false,
            physics: _SheetPhysics(this, behavior.getScrollPhysics(context)),
          ),
          child: Semantics(
            onDismiss: () => Navigator.of(context).maybePop(),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _SheetPhysics extends ScrollPhysics {
  const _SheetPhysics(this.sheet, ScrollPhysics? parent)
    : super(parent: parent);

  final _BottomSheetDragState sheet;

  @override
  _SheetPhysics applyTo(ScrollPhysics? ancestor) =>
      _SheetPhysics(sheet, buildParent(ancestor));

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    if (position.axisDirection == AxisDirection.down) {
      offset = sheet._move(offset);
    }
    return super.applyPhysicsToUserOffset(position, offset);
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    // Reversing a sheet drag must not fling the list underneath it.
    if (position.axisDirection == AxisDirection.down &&
        sheet._dragging != null) {
      return null;
    }
    return super.createBallisticSimulation(position, velocity);
  }
}
