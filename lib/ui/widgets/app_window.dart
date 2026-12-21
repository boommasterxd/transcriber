import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../core/theme/app_accent.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/app_language.dart';
import '../desktop/window_frame.dart';

typedef WindowNavigation = ({
  GlobalKey<NavigatorState>? navigatorKey,
  List<NavigatorObserver> observers,
  GlobalKey<ScaffoldMessengerState>? scaffoldMessengerKey,
});

/// The installer uses the same theme and frame before a profile exists.
class AppWindow extends StatelessWidget {
  const AppWindow({
    super.key,
    required this.language,
    required this.home,
    this.title = 'Transcriber',
    this.appearance = (
      accent: AppAccent.blue,
      mode: ThemeMode.system,
      transparent: false,
    ),
    this.navigation,
  });

  final AppLanguage language;
  final Widget home;
  final String title;
  final ({AppAccent accent, ThemeMode mode, bool transparent}) appearance;
  final WindowNavigation? navigation;

  @override
  Widget build(BuildContext context) {
    final transparent = appearance.transparent;
    return MaterialApp(
      themeAnimationDuration: AppTheme.motion(context, AppMotion.expand),
      themeAnimationCurve: AppMotion.fade,
      title: transparent ? '' : title,
      debugShowCheckedModeBanner: false,
      navigatorKey: navigation?.navigatorKey,
      navigatorObservers: navigation?.observers ?? const [],
      scaffoldMessengerKey: navigation?.scaffoldMessengerKey,
      theme: AppTheme.forView(context, Brightness.light, appearance.accent),
      darkTheme: AppTheme.forView(context, Brightness.dark, appearance.accent),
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
      themeMode: appearance.mode,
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
