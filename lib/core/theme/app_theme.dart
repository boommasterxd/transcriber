import 'package:material_ui/material_ui.dart';

import '../platform.dart';
import 'app_accent.dart';
import 'app_palette.dart';

/// Choose by interaction, independent of screen size and input device.
/// Continuous gestures and audio meters follow their own input clocks.
abstract final class AppMotion {
  static const travel = Cubic(.34, 0, .46, 1);
  static const enter = Cubic(.24, .12, .32, 1);
  static const fade = Cubic(.30, 0, .70, 1);

  static const press = Duration(milliseconds: 90);
  static const hover = Duration(milliseconds: 120);
  static const feedback = Duration(milliseconds: 160);
  static const swap = Duration(milliseconds: 200);
  static const selection = Duration(milliseconds: 220);
  static const expand = Duration(milliseconds: 260);
  static const collapse = Duration(milliseconds: 220);
  static const page = Duration(milliseconds: 300);
  static const pageExit = Duration(milliseconds: 240);
  static const sheet = Duration(milliseconds: 340);
  static const sheetExit = Duration(milliseconds: 280);
  static const brand = Duration(milliseconds: 480);

  // Match the native desktop painters in desktop/pill_motion.h.
  static const indicators = Duration(milliseconds: 1150);
  static const liveWave = Duration(milliseconds: 3600);
}

/// Select controls by host, never by screen width or device pixel ratio.
/// A split Android view still needs the same touch targets as a phone.
class AppTheme {
  const AppTheme._();

  static const fontFamily = 'Roboto';
  static const double tabletMinWidth = 720;
  static double libraryWidth(double width) => isDesktop
      ? (width * .3).clamp(300.0, 380.0)
      : (width * .34).clamp(320.0, 420.0);
  static const double dockInset = 14;
  static double get dockWidth => isDesktop ? 320 : 384;
  static double get dockPadding => isDesktop ? 4 : 6;
  static const double radiusPill = 9999;
  static const double desktopControl = 32;
  static const double desktopInset = 14;
  static const double captionHeight = desktopControl + 2 * desktopInset;

  // Keep the title bar accessible without shifting the center of the window.
  static EdgeInsets dialogInsets({double horizontal = 20}) =>
      EdgeInsets.symmetric(
        horizontal: horizontal,
        vertical: isDesktop ? captionHeight : 20,
      );

  static double get controlExtent =>
      isDesktop ? desktopControl : kMinInteractiveDimension;
  static Size get controlSize => Size.square(controlExtent);
  static double get actionHeight => isDesktop ? 36 : 54;
  static EdgeInsets get actionPadding => isDesktop
      ? const EdgeInsets.symmetric(horizontal: 12, vertical: 6)
      : const EdgeInsets.symmetric(horizontal: 16, vertical: 10);
  static double get actionFontSize => isDesktop ? 14 : 16;
  static double get toolbarIconSize => isDesktop ? 18 : 24;
  static double get toolbarGap => isDesktop ? 6 : 8;

  // Match the 2/32 switch outline and 1.5/24 task ring at any control size.
  static double toggleOutlineWidth(double height) => height / 16;

  static double get radiusCard => isDesktop ? 16 : 24;
  static double get radiusSheet => isDesktop ? 20 : 32;
  static const double gutter = 22;
  static const double readingWidth = 600;
  static const double groupGap = 24;
  static const double rowGap = 12;

  static Duration motion(
    BuildContext context, [
    Duration duration = AppMotion.feedback,
  ]) => MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;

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
          duration: sheet ? AppMotion.sheet : AppMotion.selection,
          reverseDuration: sheet ? AppMotion.sheetExit : AppMotion.feedback,
          curve: sheet ? AppMotion.travel : AppMotion.fade,
          reverseCurve: sheet ? AppMotion.travel : AppMotion.fade,
        );

  static ColorScheme _scheme(AppPalette p, AppAccent accent) =>
      ColorScheme.fromSeed(
        seedColor: accent.color,
        brightness: p.isDark ? Brightness.dark : Brightness.light,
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

  static ThemeData build(Brightness brightness, AppAccent accent) {
    final p = AppPalette.from(brightness, accent);
    final base = ThemeData(useMaterial3: true, colorScheme: _scheme(p, accent));
    final type = _textTheme(base.textTheme, p);
    final button = _buttonStyle();
    return base.copyWith(
      scaffoldBackgroundColor: p.bg,
      textTheme: type,
      listTileTheme: isDesktop ? _desktopTiles(type) : base.listTileTheme,
      tooltipTheme: isDesktop
          ? const TooltipThemeData(waitDuration: Duration(milliseconds: 600))
          : base.tooltipTheme,
      dividerColor: p.line,
      // Use one quiet, bounded ink response on Android, including dark mode.
      splashFactory: InkRipple.splashFactory,
      splashColor: p.action.withValues(alpha: 0.08),
      highlightColor: p.action.withValues(alpha: 0.045),
      hoverColor: p.action.withValues(alpha: 0.04),
      focusColor: p.action.withValues(alpha: 0.09),
      inputDecorationTheme: InputDecorationThemeData(
        isDense: isDesktop,
        prefixIconConstraints: isDesktop ? _fieldIcon : null,
        suffixIconConstraints: isDesktop ? _fieldIcon : null,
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
        insetPadding: dialogInsets(),
        backgroundColor: p.isDark ? p.surface : p.bg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusSheet),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: controlSize,
          padding: isDesktop ? const EdgeInsets.all(6) : null,
          iconSize: isDesktop ? toolbarIconSize : null,
          visualDensity: isDesktop ? VisualDensity.standard : null,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: p.accentDeep)
            .merge(button),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(foregroundColor: p.accentDeep)
            .merge(button),
      ),
      filledButtonTheme: FilledButtonThemeData(style: button),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.isDark ? p.chip : p.bg,
        contentTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: p.ink,
          height: 1.32,
          fontSize: isDesktop ? 14 : 15,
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

  static const _fieldIcon = BoxConstraints(
    minWidth: desktopControl,
    minHeight: desktopControl,
  );

  static ButtonStyle _buttonStyle() => ButtonStyle(
    minimumSize: WidgetStatePropertyAll(controlSize),
    visualDensity: isDesktop ? VisualDensity.standard : null,
    padding: isDesktop
        ? const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          )
        : null,
    iconSize: isDesktop ? WidgetStatePropertyAll(toolbarIconSize) : null,
  );

  static ListTileThemeData _desktopTiles(TextTheme type) => ListTileThemeData(
    minTileHeight: 40,
    minVerticalPadding: 7,
    minLeadingWidth: 20,
    horizontalTitleGap: 12,
    contentPadding: const EdgeInsets.symmetric(horizontal: desktopInset),
    titleTextStyle: type.bodyLarge?.copyWith(
      fontSize: actionFontSize,
      height: 1.35,
    ),
    subtitleTextStyle: type.bodySmall,
  );

  static TextTheme _textTheme(TextTheme base, AppPalette p) => base
      .apply(bodyColor: p.body, displayColor: p.ink)
      .copyWith(
        headlineLarge: TextStyle(
          fontSize: isDesktop ? 24 : 34,
          height: 1.12,
          letterSpacing: isDesktop ? -0.65 : -1.15,
          fontWeight: FontWeight.w700,
          color: p.ink,
        ),
        headlineMedium: TextStyle(
          fontSize: isDesktop ? 21 : 28,
          height: 1.15,
          letterSpacing: isDesktop ? -0.45 : -0.8,
          fontWeight: FontWeight.w700,
          color: p.ink,
        ),
        titleLarge: TextStyle(
          fontSize: isDesktop ? 18 : 21,
          height: 1.24,
          letterSpacing: -0.45,
          fontWeight: FontWeight.w700,
          color: p.ink,
        ),
        titleMedium: TextStyle(
          fontSize: isDesktop ? 15 : 17,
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
