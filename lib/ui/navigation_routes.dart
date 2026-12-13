import 'package:material_ui/material_ui.dart';

import 'screens/settings/settings_screen.dart';

/// A shared fade and slide-up transition for in-app navigation.
Route<T> fadeSlideRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 260),
    reverseTransitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (_, _, _) => page,
    transitionsBuilder: (context, animation, _, child) {
      if (MediaQuery.disableAnimationsOf(context)) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.03),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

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
      .push(fadeSlideRoute(SettingsScreen(showUpdates: showUpdates)));
}
