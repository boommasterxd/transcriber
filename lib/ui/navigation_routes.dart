import 'package:material_ui/material_ui.dart';

import '../core/theme/app_palette.dart';
import '../core/theme/app_theme.dart';
import 'screens/settings/settings_screen.dart';

/// A shared fade and slide-up transition for in-app navigation.
Route<T> fadeSlideRoute<T>(BuildContext context, Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: AppTheme.motion(context, 300),
    reverseTransitionDuration: AppTheme.motion(context, 225),
    // Build the animation graph once per route, not on every transition tick.
    pageBuilder: (context, animation, _) {
      if (MediaQuery.disableAnimationsOf(context)) return page;
      // Fade a single flat color over the cut. Only paint a fully opaque
      // incoming page, avoiding a full-screen alpha layer for complex readers.
      const cut = .36;
      final canvas = context.palette.bg;
      final cover = TweenSequence<double>([
        TweenSequenceItem(
          weight: cut,
          tween: CurveTween(curve: Curves.easeInOut),
        ),
        TweenSequenceItem(
          weight: 1 - cut,
          tween: Tween(
            begin: 1.0,
            end: 0.0,
          ).chain(CurveTween(curve: Curves.easeOutCubic)),
        ),
      ]).animate(animation);
      final reveal = animation.drive(
        CurveTween(curve: const Interval(cut, 1, curve: Curves.easeOutCubic)),
      );
      return Stack(
        fit: StackFit.expand,
        children: [
          FadeTransition(
            opacity: animation.drive(CurveTween(curve: const Threshold(cut))),
            child: ColoredBox(
              color: canvas,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, .016),
                  end: Offset.zero,
                ).animate(reveal),
                child: RepaintBoundary(child: page),
              ),
            ),
          ),
          IgnorePointer(
            child: FadeTransition(
              opacity: cover,
              child: ColoredBox(color: canvas),
            ),
          ),
        ],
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
      .push(fadeSlideRoute(context, SettingsScreen(showUpdates: showUpdates)));
}
