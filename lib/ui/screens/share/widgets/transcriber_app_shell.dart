import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme_mode.dart';
import '../../../../core/toast.dart' show showAppToast;
import '../../../../state/launcher_icon_provider.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/app_window.dart';

/// Shared theme and localization shell for the main and translucent apps.
class TranscriberAppShell extends ConsumerWidget {
  const TranscriberAppShell({
    super.key,
    required this.home,
    this.navigatorKey,
    this.observers = const [],
    this.scaffoldMessengerKey,
    this.transparent = false,
  });

  final Widget home;
  final GlobalKey<NavigatorState>? navigatorKey;
  final List<NavigatorObserver> observers;
  final GlobalKey<ScaffoldMessengerState>? scaffoldMessengerKey;
  final bool transparent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(launcherIconProvider, (_, next) {
      if (next.hasError) {
        showAppToast(
          ref.read(stringsProvider).iconUpdateFailed,
          isError: true,
          messenger: scaffoldMessengerKey?.currentState,
        );
      }
    });
    final themeMode = ref.watch(
      settingsControllerProvider.select((settings) => settings.themeMode),
    );
    final accent = ref.watch(
      settingsControllerProvider.select((settings) => settings.accent),
    );
    final language = ref.watch(
      settingsControllerProvider.select((settings) => settings.language),
    );

    return AppWindow(
      home: home,
      navigation: (
        navigatorKey: navigatorKey,
        observers: observers,
        scaffoldMessengerKey: scaffoldMessengerKey,
      ),
      appearance: (
        mode: themeMode.flutterThemeMode,
        accent: accent,
        transparent: transparent,
      ),
      language: language,
    );
  }
}
