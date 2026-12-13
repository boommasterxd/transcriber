import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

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

/// Crossfade compact, mutually exclusive views. Identity must describe a state,
/// never a timer tick, audio sample, or individual keystroke.
class MotionSwap extends StatelessWidget {
  const MotionSwap({
    super.key,
    required this.value,
    required this.child,
    this.alignment = Alignment.center,
  });

  final Object? value;
  final Widget child;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: AppTheme.motion(context),
      reverseDuration: AppTheme.motion(context, 155),
      // Fade the old label first so two strings never compete for the same space.
      switchInCurve: const Interval(.28, 1, curve: Curves.easeOutCubic),
      switchOutCurve: const Interval(.52, 1, curve: Curves.easeInOut),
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
