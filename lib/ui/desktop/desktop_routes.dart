import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/hover_icon.dart';
import '../widgets/app_dialog.dart';

final desktopRoutes = DesktopRoutes();

/// The gate on the root route owns the native session. Keep its file queue
/// and quit handling reachable from settings, modal routes and the tray.
final class DesktopRoutes extends NavigatorObserver {
  Route<dynamic>? top;
  VoidCallback? changed;
  VoidCallback? requestQuit;
  Future<void> Function()? restart;
  Future<void> Function()? installUpdate;
  Future<void> Function()? reset;

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    top = topRoute;
    changed?.call();
  }
}

Future<bool> confirmDesktopQuit(BuildContext context, AppStrings strings) =>
    showDecision(
      context,
      AppDialog(
        title: strings.desktopQuit,
        symbol: const MotionIcon(AppIcons.power),
        labels: (cancel: strings.cancel, confirm: strings.desktopQuit),
        content: Text(strings.desktopQuitWarning),
        destructive: true,
      ),
    );
