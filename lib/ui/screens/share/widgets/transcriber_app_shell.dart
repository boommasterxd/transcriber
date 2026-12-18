import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/platform.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_theme_mode.dart';
import '../../../../core/toast.dart' show showAppToast;
import '../../../../state/launcher_icon_provider.dart';
import '../../../../state/settings_controller.dart';
import '../../../desktop/window_frame.dart';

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

    return MaterialApp(
      themeAnimationDuration: AppTheme.motion(context, AppMotion.expand),
      themeAnimationCurve: AppMotion.fade,
      title: transparent ? '' : 'Transcriber',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      navigatorObservers: observers,
      scaffoldMessengerKey: scaffoldMessengerKey,
      theme: AppTheme.build(Brightness.light, accent),
      darkTheme: AppTheme.build(Brightness.dark, accent),
      builder: (context, child) => LayoutBuilder(
        builder: (context, constraints) {
          final safe = MediaQuery.paddingOf(context);
          final inset = ((constraints.maxWidth - safe.horizontal - 480) / 2)
              .clamp(14.0, double.infinity);
          return SnackBarTheme(
            data: SnackBarTheme.of(context).copyWith(
              insetPadding: EdgeInsets.only(
                left: inset,
                right: inset,
                top: isDesktop && !transparent
                    ? AppTheme.captionHeight + 6
                    : safe.top + 10,
                bottom: 10,
              ),
            ),
            child: transparent ? child! : WindowFrame.wrap(child!),
          );
        },
      ),
      themeMode: themeMode.flutterThemeMode,
      locale: Locale(language.code),
      supportedLocales: const [Locale('de'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      color: transparent ? Colors.transparent : null,
      home: home,
    );
  }
}
