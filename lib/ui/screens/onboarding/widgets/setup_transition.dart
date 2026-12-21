import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../widgets/motion_transition.dart';

enum _Surface { setup, library }

/// Desktop steps share a canvas. On completion the library brings its own
/// opaque canvas, so leave the last setup page underneath until it is covered.
class SetupTransition extends StatelessWidget {
  const SetupTransition.step({
    required Object step,
    required this.child,
    super.key,
  }) : _identity = step;

  const SetupTransition.library({
    required bool ready,
    required this.child,
    super.key,
  }) : _identity = ready ? _Surface.library : _Surface.setup;

  final Object _identity;

  final Widget child;

  @override
  Widget build(BuildContext context) => MotionSwitcher(
    switcher: AnimatedSwitcher(
      duration: AppMotion.swap,
      switchInCurve: _identity is _Surface
          ? AppMotion.fade
          : const Interval(.16, 1, curve: AppMotion.enter),
      switchOutCurve: const Interval(.38, 1, curve: AppMotion.fade),
      transitionBuilder: _transition,
      layoutBuilder: _stack,
      child: KeyedSubtree(key: ValueKey<Object>(_identity), child: child),
    ),
  );

  static Widget _transition(Widget child, Animation<double> animation) {
    // MotionSwitcher adds a key to keep the current page mounted.
    if (child is KeyedSubtree &&
        child.child.key == const ValueKey<Object>(_Surface.setup)) {
      return child;
    }
    return MotionInteractionGate(
      opacity: animation,
      child: FadeTransition(opacity: animation, child: child),
    );
  }

  static Widget _stack(Widget? current, List<Widget> previous) => Stack(
    fit: StackFit.expand,
    children: [
      for (final page in previous) motionContent(true, page),
      if (current != null) motionContent(false, current),
    ],
  );
}
