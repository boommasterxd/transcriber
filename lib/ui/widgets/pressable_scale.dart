import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'keyboard_action_target.dart';

/// Briefly scales down its child to acknowledge touch or keyboard activation.
class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    required this.action,
    this.pressedScale = 0.975,
    this.liveRegion = false,
  });

  final Widget child;
  final KeyboardAction action;
  final double pressedScale;
  final bool liveRegion;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale>
    with SingleTickerProviderStateMixin {
  late final _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 90),
    reverseDuration: const Duration(milliseconds: 165),
  )..addStatusListener(_finishTap);
  bool _held = false;

  // A short tap can start and end between frames. Complete the compression
  // without delaying the action. Scrolling starts the release immediately.
  void _finishTap(AnimationStatus status) {
    if (status == AnimationStatus.completed && !_held) _press.reverse();
  }

  void _down() {
    _held = true;
    _press.forward();
  }

  void _up() {
    _held = false;
    if (_press.isCompleted) _press.reverse();
  }

  void _cancel() {
    _held = false;
    _press.reverse();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _held = false;
      _press.reset();
    }
  }

  @override
  void didUpdateWidget(PressableScale oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_held && widget.action.onActivate == null) _cancel();
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return KeyboardActionTarget(
      action: widget.action,
      liveRegion: widget.liveRegion,
      pressFeedback: reduced
          ? null
          : (onDown: _down, onUp: _up, onCancel: _cancel),
      child: ScaleTransition(
        scale: _press
            .drive(CurveTween(curve: AppMotion.fade))
            .drive(Tween(begin: 1.0, end: reduced ? 1.0 : widget.pressedScale)),
        child: widget.child,
      ),
    );
  }
}
