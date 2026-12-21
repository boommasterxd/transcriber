import 'keyboard_action_target.dart';

/// Buttons use a stronger press response than full-width rows.
class PressableScale extends KeyboardActionTarget {
  const PressableScale({
    super.key,
    required super.child,
    required super.action,
    super.pressedScale = .975,
    super.liveRegion,
  });
}
