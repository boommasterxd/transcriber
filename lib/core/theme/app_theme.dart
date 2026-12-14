import 'package:material_ui/material_ui.dart';

import 'app_accent.dart';
import 'app_palette.dart';

/// Travel starts and ends at rest. Use the gentler arrival for short reveals
/// and symmetric opacity for two surfaces sharing the same transition.
abstract final class AppMotion {
  static const travel = Cubic(.34, 0, .46, 1);
  static const enter = Cubic(.24, .12, .32, 1);
  static const fade = Cubic(.30, 0, .70, 1);
  static const expand = Duration(milliseconds: 300);
  static const collapse = Duration(milliseconds: 245);
}

/// Shared geometry and type scale for the phone, split view and keyboard.
class AppTheme {
  const AppTheme._();

  static const fontFamily = 'Roboto';
  static const double tabletMinWidth = 720;
  static double libraryWidth(double width) => (width * .34).clamp(320.0, 420.0);
  static const double dockInset = 14;
  static const double dockWidth = 384;
  static const double radiusPill = 9999;
  static const double actionHeight = 54;
  static const Size controlSize = Size.square(kMinInteractiveDimension);
  static const double toolbarIconSize = 24;
  static const double toolbarGap = 8;
  static const double radiusCard = 24;
  static const double radiusSheet = 32;
  static const double gutter = 22;
  static const double readingWidth = 600;
  static const double groupGap = 24;
  static const double rowGap = 12;

  static Duration motion(BuildContext context, [int milliseconds = 200]) =>
      MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : Duration(milliseconds: milliseconds);

  static AnimationStyle expansionMotion(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? AnimationStyle.noAnimation
      : const AnimationStyle(
          duration: AppMotion.expand,
          reverseDuration: AppMotion.collapse,
          curve: AppMotion.travel,
          reverseCurve: AppMotion.travel,
        );

  static AnimationStyle overlayMotion(
    BuildContext context, {
    bool sheet = false,
  }) => MediaQuery.disableAnimationsOf(context)
      ? AnimationStyle.noAnimation
      : AnimationStyle(
          duration: Duration(milliseconds: sheet ? 360 : 230),
          reverseDuration: Duration(milliseconds: sheet ? 300 : 185),
          curve: sheet ? AppMotion.travel : AppMotion.fade,
          reverseCurve: sheet ? AppMotion.travel : AppMotion.fade,
        );

  static ThemeData build(Brightness brightness, AppAccent accent) {
    final p = AppPalette.from(brightness, accent);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: accent.color,
          brightness: brightness,
        ).copyWith(
          surface: p.bg,
          surfaceContainerHighest: p.chip,
          surfaceContainerHigh: p.surface,
          surfaceContainer: p.surface,
          onSurface: p.ink,
          onSurfaceVariant: p.muted,
          primary: p.action,
          onPrimary: p.onAction,
          primaryContainer: p.accentSoft,
          onPrimaryContainer: p.accentDeep,
          outline: p.muted,
          outlineVariant: p.line,
          error: p.coralInk,
        );
    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    return base.copyWith(
      scaffoldBackgroundColor: p.bg,
      textTheme: _textTheme(base.textTheme, p),
      dividerColor: p.line,
      // Use one quiet, bounded ink response on Android, including dark mode.
      splashFactory: InkRipple.splashFactory,
      splashColor: p.action.withValues(alpha: 0.08),
      highlightColor: p.action.withValues(alpha: 0.045),
      hoverColor: p.action.withValues(alpha: 0.04),
      focusColor: p.action.withValues(alpha: 0.09),
      inputDecorationTheme: InputDecorationThemeData(
        hoverColor: p.action.withValues(alpha: 0.035),
        prefixIconColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.focused) ? p.action : p.muted,
        ),
      ),
      appBarTheme: AppBarThemeData(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: p.bg,
        foregroundColor: p.ink,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.isDark ? p.surface : p.bg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusSheet),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(minimumSize: controlSize),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.accentDeep,
          minimumSize: controlSize,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.accentDeep,
          minimumSize: controlSize,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: controlSize),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.isDark ? p.chip : p.bg,
        contentTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: p.ink,
          height: 1.32,
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
        actionTextColor: p.accentDeep,
        actionBackgroundColor: p.accentSoft,
        elevation: 0,
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(21),
          side: BorderSide(color: p.isDark ? p.line2 : p.line),
        ),
      ),
      extensions: [p],
    );
  }

  static TextTheme _textTheme(TextTheme base, AppPalette p) => base
      .apply(bodyColor: p.body, displayColor: p.ink)
      .copyWith(
        headlineLarge: TextStyle(
          fontSize: 34,
          height: 1.12,
          letterSpacing: -1.15,
          fontWeight: FontWeight.w700,
          color: p.ink,
        ),
        headlineMedium: TextStyle(
          fontSize: 28,
          height: 1.15,
          letterSpacing: -0.8,
          fontWeight: FontWeight.w700,
          color: p.ink,
        ),
        titleLarge: TextStyle(
          fontSize: 21,
          height: 1.24,
          letterSpacing: -0.45,
          fontWeight: FontWeight.w700,
          color: p.ink,
        ),
        titleMedium: TextStyle(
          fontSize: 17,
          height: 1.28,
          letterSpacing: -0.25,
          fontWeight: FontWeight.w600,
          color: p.ink,
        ),
        bodyLarge: TextStyle(fontSize: 16, height: 1.48, color: p.body),
        bodySmall: TextStyle(fontSize: 13, height: 1.4, color: p.muted),
      )
      .apply(fontFamily: fontFamily);

  static TextStyle mono({
    required Color color,
    double size = 12,
    FontWeight weight = FontWeight.w600,
  }) => TextStyle(
    fontFeatures: const [FontFeature.tabularFigures()],
    color: color,
    fontSize: size,
    fontWeight: weight,
  );
}
