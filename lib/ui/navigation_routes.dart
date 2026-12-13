import 'package:material_ui/material_ui.dart';

import 'route_motion.dart';
import 'screens/settings/settings_screen.dart';

Future<void> openSettingsRoute(
  BuildContext context, {
  bool showUpdates = true,
}) {
  final focus = FocusManager.instance.primaryFocus;
  if (focus != null &&
      focus.context?.findAncestorWidgetOfExactType<EditableText>() != null) {
    focus.unfocus();
  }
  return Navigator.of(context)
      .push(fadeSlideRoute(context, SettingsScreen(showUpdates: showUpdates)));
}
