import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

import '../platform.dart';
import 'app_accent.dart';
import 'app_palette.dart';
import 'hover_intent.dart';

part 'app_buttons.dart';
part 'app_fields.dart';
part 'app_rows.dart';
part 'app_surfaces.dart';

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
  static const glide = Duration(milliseconds: 185);
  static const icon = Duration(milliseconds: 300);
  static const gesture = Duration(milliseconds: 600);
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

  static const fontFamily = 'Geist';
  static const double tabletMinWidth = 720;
  static double libraryWidth(double width) => isDesktop
      ? (width * .3).clamp(300.0, 380.0)
      : (width * .34).clamp(320.0, 420.0);
  static const double dockInset = 14;
  static double get dockWidth => isDesktop ? 320 : 384;
  static double get dockPadding => isDesktop ? 4 : 6;
  static const double radiusPill = 9999;
  static const double desktopControl = 32;
  // Match the native desktop pill's target and visible bar height.
  static const double desktopPillHeight = 44;
  static const double mobilePillWidth = 390;
  static const double mobilePillBar = 56;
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
  static double get actionInset => isDesktop ? 12 : 16;
  static EdgeInsets get actionPadding => EdgeInsets.symmetric(
    horizontal: actionInset,
    vertical: isDesktop ? 6 : 10,
  );
  static double get actionFontSize => isDesktop ? 14 : 16;
  static double get fieldIconSize => isDesktop ? 18 : 22;
  static double get fieldActionExtent =>
      isDesktop ? actionHeight : controlExtent;
  static double get toolbarIconSize => isDesktop ? 18 : 24;
  static double get toolbarGap => isDesktop ? 6 : 8;

  static double get radiusCard => isDesktop ? 16 : 24;
  static BorderRadius get preferenceRadius =>
      BorderRadius.circular(isDesktop ? 10 : 14);
  static double get cardInset => isDesktop ? 16 : 20;
  static double get cardGap => isDesktop ? 12 : 20;
  static double get radiusSheet => isDesktop ? 20 : 32;
  static const double gutter = 22;
  static const double dialogMarkExtent = 42;
  static const EdgeInsets modalSides = EdgeInsets.symmetric(horizontal: gutter);

  // Give the outer circles square slots. The smaller circle then gains the
  // same extra space above and beside it without changing its hit target.
  static double get dialogSlotExtent =>
      controlExtent > dialogMarkExtent ? controlExtent : dialogMarkExtent;

  static EdgeInsets sheetContentPadding({
    double top = 12,
    double bottom = 16,
  }) => EdgeInsets.fromLTRB(gutter, isDesktop ? top : 0, gutter, bottom);

  static const double readingWidth = 600;
  static const double groupGap = 24;
  static const double rowGap = 12;
  static const double noteMarkerSize = 26;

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
        primary: p.controlFill,
        onPrimary: p.onControlFill,
        primaryContainer: p.accentSoft,
        onPrimaryContainer: p.accentDeep,
        outline: p.controlOutline.color,
        outlineVariant: p.line,
        error: p.coralInk,
      );

  // Recreating the theme on an ordinary state change starts a spurious
  // AnimatedTheme transition. Retain just the current light and dark pair.
  static final _views =
      <
        Brightness,
        ({(TargetPlatform, AppAccent, bool) key, ThemeData theme})
      >{};

  static ThemeData forView(
    BuildContext context,
    Brightness brightness,
    AppAccent accent,
  ) {
    final contrast = MediaQuery.highContrastOf(context);
    final key = (defaultTargetPlatform, accent, contrast);
    final current = _views[brightness];
    if (current != null && current.key == key) return current.theme;
    final theme = build(brightness, accent, highContrast: contrast);
    _views[brightness] = (key: key, theme: theme);
    return theme;
  }

  static ThemeData build(
    Brightness brightness,
    AppAccent accent, {
    bool highContrast = false,
  }) {
    final p = AppPalette.from(brightness, accent, highContrast: highContrast);
    final base = ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      colorScheme: _scheme(p, accent),
    );
    final type = _textTheme(base.textTheme, p);
    final button = AppButtons._base;
    return base.copyWith(
      scaffoldBackgroundColor: p.bg,
      textTheme: type,
      scrollbarTheme: p._scrollbar,
      listTileTheme: (isDesktop ? AppRows._desktop(type) : base.listTileTheme)
          .copyWith(shape: AppRows._shape),
      expansionTileTheme: AppRows._expansion,
      tooltipTheme: p._tooltip,
      dividerColor: p.line,
      dividerTheme: DividerThemeData(color: p.line, thickness: 1),
      // Use one quiet, bounded ink response on Android, including dark mode.
      splashFactory: InkRipple.splashFactory,
      splashColor: p.action.withValues(alpha: 0.08),
      highlightColor: p.action.withValues(alpha: 0.045),
      hoverColor: p.action.withValues(alpha: 0.04),
      focusColor: p.action.withValues(alpha: 0.09),
      inputDecorationTheme: AppFields._theme(p, type),
      textSelectionTheme: TextSelectionThemeData(cursorColor: p.action),
      appBarTheme: AppBarThemeData(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: p.bg,
        foregroundColor: p.ink,
      ),
      dialogTheme: p._dialog,
      bottomSheetTheme: p._bottomSheet,
      popupMenuTheme: p._menu,
      iconButtonTheme: AppButtons._icons,
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: p.accentDeep)
            .merge(button),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.body,
          side: p.controlOutline,
          shape: const StadiumBorder(),
          textStyle: type.labelLarge,
        ).merge(button),
      ),
      filledButtonTheme: FilledButtonThemeData(style: button),
      snackBarTheme: p._snackBar,
      extensions: [p],
    );
  }

  static TextTheme _textTheme(TextTheme base, AppPalette p) => base
      .apply(bodyColor: p.body, displayColor: p.ink)
      .copyWith(
        headlineLarge: TextStyle(
          fontSize: isDesktop ? 24 : 34,
          height: 1.12,
          letterSpacing: isDesktop ? -0.75 : -1.1,
          fontWeight: FontWeight.w700,
          color: p.ink,
        ),
        headlineMedium: TextStyle(
          fontSize: isDesktop ? 21 : 28,
          height: 1.15,
          letterSpacing: isDesktop ? -0.55 : -0.8,
          fontWeight: FontWeight.w700,
          color: p.ink,
        ),
        titleLarge: TextStyle(
          fontSize: isDesktop ? 18 : 21,
          height: 1.24,
          letterSpacing: -0.4,
          fontWeight: FontWeight.w600,
          color: p.ink,
        ),
        titleMedium: TextStyle(
          fontSize: isDesktop ? 15 : 17,
          height: 1.28,
          letterSpacing: -0.25,
          fontWeight: FontWeight.w600,
          color: p.ink,
        ),
        bodyLarge: TextStyle(
          fontSize: 16,
          height: 1.5,
          letterSpacing: -0.1,
          color: p.body,
        ),
        bodyMedium: base.bodyMedium?.copyWith(
          letterSpacing: 0,
          height: 1.45,
          color: p.body,
        ),
        bodySmall: TextStyle(fontSize: 13, height: 1.4, color: p.muted),
      )
      .apply(fontFamily: fontFamily);

  static TextStyle mono({
    required Color color,
    double size = 12,
    FontWeight weight = FontWeight.w600,
  }) => TextStyle(
    fontFamily: fontFamily,
    fontFeatures: const [FontFeature.tabularFigures()],
    color: color,
    fontSize: size,
    fontWeight: weight,
  );
}
