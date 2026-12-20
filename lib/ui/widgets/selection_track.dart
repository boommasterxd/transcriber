import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';

bool _motionEnabled(BuildContext context) =>
    !MediaQuery.disableAnimationsOf(context) &&
    TickerMode.valuesOf(context).enabled;

/// Fixed cells can move their marker in units of its own size. Replace an
/// in-flight slide immediately when motion is turned off.
class SelectionSlide extends StatelessWidget {
  const SelectionSlide({super.key, required this.offset, required this.child});

  final Offset offset;
  final Widget child;

  @override
  Widget build(BuildContext context) => _motionEnabled(context)
      ? AnimatedSlide(
          offset: offset,
          duration: AppMotion.selection,
          curve: AppMotion.travel,
          child: child,
        )
      : FractionalTranslation(translation: offset, child: child);
}

/// One travelling background for a group of variable-height choices. At rest
/// the selected row owns the tint, so it follows scrolling and recycled rows.
class SelectionTrack extends StatefulWidget {
  const SelectionTrack({
    super.key,
    required this.value,
    required this.child,
    this.trailing,
    this.onCards = false,
  });

  final Object? value;
  final Widget child;
  final Widget? trailing;

  /// Move the tint over opaque cards so it stays visible between rows.
  final bool onCards;

  @override
  State<SelectionTrack> createState() => _SelectionTrackState();
}

class _SelectionTrackState extends State<SelectionTrack>
    with SingleTickerProviderStateMixin {
  AnimationController? _slide;
  _SelectionTargetState? target;
  _Travel? _travel;
  bool _enabled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _enabled = _motionEnabled(context);
    if (!_enabled) _reset();
  }

  @override
  void didUpdateWidget(SelectionTrack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value == oldWidget.value) return;
    final start = _travel?.current ?? (_enabled ? _bounds() : null);
    target = null;
    _reset();
    if (start == null || widget.value == null) return;

    // Keep the last painted position through this rebuild. The destination
    // may wrap differently after selection or be mounted lazily by a sliver.
    final slide = _slide ??= AnimationController(
      vsync: this,
      duration: AppMotion.selection,
    )..addStatusListener(_finish);
    final travel = _travel = _Travel(slide, start);
    slide.forward(from: 0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || travel != _travel) return;
      final end = _bounds();
      if (end == null || end == start) {
        setState(_reset);
      } else {
        travel.end = end;
      }
    });
  }

  RRect? _bounds() {
    final row = target;
    if (row == null || !row.mounted) return null;
    // An entering row already carries its own highlight. Its unclipped
    // bounds are not a stable destination while its section expands.
    if (widget.onCards) {
      final reveal = row.context
          .findAncestorWidgetOfExactType<SizeTransition>();
      if (reveal != null && !reveal.sizeFactor.isCompleted) return null;
    }
    final box = row.context.findRenderObject() as RenderBox?;
    final root = context.findRenderObject() as RenderBox?;
    if (box == null ||
        !box.attached ||
        !box.hasSize ||
        root == null ||
        !root.hasSize) {
      return null;
    }
    final offset = box.localToGlobal(Offset.zero, ancestor: root);
    final rect = offset & box.size;
    if (!rect.isFinite || !(Offset.zero & root.size).overlaps(rect)) {
      return null;
    }
    return row.widget.radius.toRRect(rect).scaleRadii();
  }

  void _reset() {
    _travel = null;
    _slide?.stop();
  }

  void _finish(AnimationStatus status) {
    if (status == AnimationStatus.completed) setState(_reset);
  }

  bool _relayout(Notification event) {
    if (_travel != null) {
      // Scroll notifications arrive during layout. Return the tint to the
      // actual row before the next tick rather than chasing old coordinates.
      final travel = _travel;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && travel == _travel) setState(_reset);
      });
    }
    return false;
  }

  @override
  void dispose() {
    _slide?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _SelectionScope(
    track: this,
    travelling: _travel != null,
    child: NotificationListener<ScrollUpdateNotification>(
      onNotification: _relayout,
      child: NotificationListener<SizeChangedLayoutNotification>(
        onNotification: _relayout,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            if (widget.onCards) SizeChangedLayoutNotifier(child: widget.child),
            if (_travel case final travel?)
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _TintPainter(travel, _tint(context)),
                      child: _trailing(travel),
                    ),
                  ),
                ),
              ),
            if (!widget.onCards) SizeChangedLayoutNotifier(child: widget.child),
          ],
        ),
      ),
    ),
  );

  Color _tint(BuildContext context) => widget.onCards
      ? context.palette.cardSelection
      : context.palette.accentSoft;

  Widget? _trailing(_Travel travel) {
    final mark = widget.trailing;
    if (mark == null) return null;
    return Flow(
      delegate: _TrailingMark(
        travel,
        AlignmentDirectional.centerEnd.resolve(Directionality.of(context)),
      ),
      children: [mark],
    );
  }
}

/// Keep one trailing mark centred on the moving fill, even across a change
/// in row height. Only its paint transform depends on animation ticks.
class _TrailingMark extends FlowDelegate {
  _TrailingMark(this.travel, this.alignment) : super(repaint: travel.progress);

  final _Travel travel;
  final Alignment alignment;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      constraints.loosen();

  @override
  void paintChildren(FlowPaintingContext context) {
    final mark = alignment.inscribe(
      context.getChildSize(0)!,
      travel.current.outerRect,
    );
    context.paintChild(
      0,
      transform: Matrix4.translationValues(mark.left, mark.top, 0),
    );
  }

  @override
  bool shouldRepaint(_TrailingMark old) =>
      travel != old.travel || alignment != old.alignment;
}

class _SelectionScope extends InheritedWidget {
  const _SelectionScope({
    required this.track,
    required this.travelling,
    required super.child,
  });

  final _SelectionTrackState track;
  final bool travelling;

  @override
  bool updateShouldNotify(_SelectionScope oldWidget) =>
      track != oldWidget.track || travelling != oldWidget.travelling;
}

class _Travel {
  _Travel(this.progress, this.start) : end = start;
  final Animation<double> progress;
  final RRect start;
  RRect end;

  RRect get current =>
      RRect.lerp(start, end, AppMotion.travel.transform(progress.value))!;
}

class _TintPainter extends CustomPainter {
  _TintPainter(this.travel, this.color) : super(repaint: travel.progress);

  final _Travel travel;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    canvas.drawRRect(travel.current, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TintPainter old) =>
      travel != old.travel || color != old.color;
}

/// Only the fill moves. Hit testing, focus, selection semantics and labels
/// always belong to the destination, independently of the pointer highlight.
class SelectionTarget extends StatefulWidget {
  const SelectionTarget({
    super.key,
    required this.selected,
    required this.radius,
    required this.child,
  });

  final bool selected;
  final BorderRadius radius;
  final Widget child;

  @override
  State<SelectionTarget> createState() => _SelectionTargetState();
}

class _SelectionTargetState extends State<SelectionTarget> {
  _SelectionTrackState? _track;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _unbind();
    _track = context
        .dependOnInheritedWidgetOfExactType<_SelectionScope>()
        ?.track;
    if (widget.selected) _track?.target = this;
  }

  @override
  void didUpdateWidget(SelectionTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected) {
      _track?.target = this;
    } else {
      _unbind();
    }
  }

  void _unbind() {
    if (_track?.target == this) _track!.target = null;
  }

  @override
  void deactivate() {
    _unbind();
    super.deactivate();
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.selected && _track?._travel == null;
    final mark = _track?.widget.trailing;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: active
            ? _track?._tint(context) ?? context.palette.accentSoft
            : null,
        borderRadius: widget.radius,
      ),
      child: mark == null
          ? widget.child
          : Stack(
              fit: StackFit.passthrough,
              children: [
                widget.child,
                if (active)
                  PositionedDirectional(
                    top: 0,
                    bottom: 0,
                    end: 0,
                    child: IgnorePointer(child: Center(child: mark)),
                  ),
              ],
            ),
    );
  }
}
