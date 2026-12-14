import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Resizes in place. Keep the anchor at the control that triggered the change.
class MotionSize extends StatefulWidget {
  const MotionSize({
    super.key,
    required this.child,
    this.alignment = Alignment.topCenter,
    this.clipBehavior = Clip.hardEdge,
  });

  final Widget child;
  final AlignmentGeometry alignment;
  final Clip clipBehavior;

  @override
  State<MotionSize> createState() => _MotionSizeState();
}

class _MotionSizeState extends State<MotionSize> {
  final _contentKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    // Keep editors and players mounted across preference changes. A zero
    // duration AnimatedSize can mark itself dirty during layout.
    final content = KeyedSubtree(key: _contentKey, child: widget.child);
    if (MediaQuery.disableAnimationsOf(context)) return content;
    return AnimatedSize(
      alignment: widget.alignment,
      clipBehavior: widget.clipBehavior,
      duration: const Duration(milliseconds: 260),
      reverseDuration: const Duration(milliseconds: 210),
      curve: Curves.easeOutCubic,
      child: content,
    );
  }
}

/// A single reversible track for optional rows, including their spacing.
/// A disappearing row stops receiving input immediately, even on a quick retap.
class MotionReveal extends StatefulWidget {
  const MotionReveal({
    super.key,
    required this.child,
    this.axis = Axis.vertical,
    this.alignment = AlignmentDirectional.topStart,
  });

  final Widget? child;
  final Axis axis;
  final AlignmentGeometry alignment;

  @override
  State<MotionReveal> createState() => _MotionRevealState();
}

class _MotionRevealState extends State<MotionReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      value: widget.child == null ? 0 : 1,
      duration: const Duration(milliseconds: 260),
      reverseDuration: const Duration(milliseconds: 210),
    )..addStatusListener(_release);
  }

  Widget? _outgoing;
  bool _reduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    if (_reduced) _settle();
  }

  void _settle() {
    _outgoing = null;
    _controller.value = widget.child == null ? 0 : 1;
  }

  void _release(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && _outgoing != null) {
      setState(() => _outgoing = null);
    }
  }

  @override
  void didUpdateWidget(MotionReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.child == null) == (widget.child == null)) return;
    if (_reduced) {
      _settle();
    } else if (widget.child != null) {
      _outgoing = null;
      _controller.forward();
    } else {
      _outgoing = _controller.isDismissed ? null : oldWidget.child;
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.child;
    final content = current ?? _outgoing;
    if (content == null) return const SizedBox.shrink();
    final horizontal = widget.axis == Axis.horizontal;
    return AnimatedBuilder(
      animation: _controller,
      builder: (_, child) {
        final size = Curves.easeInOutCubic.transform(_controller.value);
        return ClipRect(
          clipBehavior: _controller.isCompleted ? Clip.none : Clip.hardEdge,
          child: Align(
            alignment: widget.alignment,
            widthFactor: horizontal ? size : 1,
            heightFactor: horizontal ? 1 : size,
            child: child,
          ),
        );
      },
      child: FadeTransition(
        opacity: _controller.drive(
          CurveTween(curve: const Interval(.52, 1, curve: Curves.easeInOut)),
        ),
        child: motionContent(current == null, content),
      ),
    );
  }
}

/// Replace mutually exclusive views. Identity must describe a state,
/// never a timer tick, audio sample, or individual keystroke.
class MotionSwap extends StatelessWidget {
  const MotionSwap({
    super.key,
    required this.value,
    required this.child,
    this.alignment = Alignment.center,
    this.crossFade = false,
  });

  final Object? value;
  final Widget child;
  final AlignmentGeometry alignment;
  final bool crossFade;

  @override
  Widget build(BuildContext context) {
    // Overlap large surfaces briefly, without the near-empty frame used
    // between short labels. Match both directions to the same clock.
    final duration = AppTheme.motion(context, crossFade ? 260 : 200);
    const paneCurve = Interval(.20, 1, curve: Curves.easeInOut);
    return AnimatedSwitcher(
      duration: duration,
      reverseDuration: crossFade ? duration : AppTheme.motion(context, 155),
      switchInCurve: crossFade
          ? paneCurve
          : const Interval(.28, 1, curve: Curves.easeOutCubic),
      switchOutCurve: crossFade
          ? paneCurve
          : const Interval(.52, 1, curve: Curves.easeInOut),
      // A quick A-B-A change can leave two instances of A in flight. Scope
      // the transition key to its animation, independent of the content key.
      transitionBuilder: _fade,
      layoutBuilder: (current, previous) => Stack(
        alignment: alignment,
        fit: StackFit.passthrough,
        children: [
          for (final entry in previous) motionContent(true, entry),
          if (current != null) motionContent(false, current),
        ],
      ),
      child: KeyedSubtree(key: ValueKey(value), child: child),
    );
  }

  static Widget _fade(Widget child, Animation<double> animation) =>
      FadeTransition(
        key: ObjectKey(animation),
        opacity: animation,
        child: child,
      );
}

/// Temporarily retain outgoing visuals without leaving a second interactive
/// or focusable copy of a control in the screen.
Widget motionContent(bool inactive, Widget child) => IgnorePointer(
  key: child.key is LocalKey ? child.key : null,
  ignoring: inactive,
  child: ExcludeSemantics(
    excluding: inactive,
    child: ExcludeFocus(
      excluding: inactive,
      child: TickerMode(enabled: !inactive, child: child),
    ),
  ),
);

/// Change the visible page without keeping a second active screen or editor.
class MotionPane extends StatefulWidget {
  const MotionPane({
    super.key,
    required this.value,
    required this.child,
    this.enter = false,
  }) : _sliver = false;

  /// Lazily display new search results as a unit, never on a scroll tick.
  const MotionPane.sliver({
    super.key,
    required this.value,
    required Widget sliver,
  }) : _sliver = true,
       enter = true,
       child = sliver;

  final Object? value;
  final Widget child;
  final bool enter;
  final bool _sliver;

  @override
  State<MotionPane> createState() => _MotionPaneState();
}

class _MotionPaneState extends State<MotionPane>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(vsync: this, value: 1);
  late final _entry = _clock.drive(CurveTween(curve: Curves.easeOutCubic));
  bool _started = false;
  bool _reduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    if (_reduced) {
      _clock.value = 1;
    } else if (!_started && widget.enter) {
      _play();
    }
    _started = true;
  }

  @override
  void didUpdateWidget(MotionPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_reduced && oldWidget.value != widget.value) _play();
  }

  void _play() {
    _clock.duration = Duration(milliseconds: widget._sliver ? 205 : 230);
    _clock.forward(from: 0);
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final key = ValueKey(widget.value);
    if (widget._sliver) {
      return SliverFadeTransition(
        key: key,
        opacity: _entry,
        sliver: widget.child,
      );
    }
    // Move the opacity layer. The page itself keeps its display list.
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _entry,
        builder: (_, child) => Transform.translate(
          offset: Offset(0, 9 * (1 - _entry.value)),
          child: child,
        ),
        child: FadeTransition(key: key, opacity: _entry, child: widget.child),
      ),
    );
  }
}
