part of 'app_theme.dart';

/// Shared row metrics for preferences, navigation and expandable help.
abstract final class AppRows {
  static double get inset => isDesktop ? AppTheme.desktopInset : 12;
  static double get height => isDesktop ? 54 : 60;
  static double get vertical => isDesktop ? 14 : 16;
  static double get iconSize => isDesktop ? 20 : 24;
  static EdgeInsets get _padding => EdgeInsets.symmetric(horizontal: inset);
  static RoundedRectangleBorder get _shape =>
      RoundedRectangleBorder(borderRadius: AppTheme.preferenceRadius);

  static ExpansionTileThemeData get _expansion {
    // Help lives inside a desktop dialog or a standalone Android settings row.
    final shape = isDesktop ? const Border() : _shape;
    return ExpansionTileThemeData(
      shape: shape,
      collapsedShape: shape,
      tilePadding: isDesktop ? null : _padding,
    );
  }

  static ListTileThemeData _desktop(TextTheme type) => ListTileThemeData(
    minTileHeight: 40,
    minVerticalPadding: 7,
    minLeadingWidth: iconSize,
    horizontalTitleGap: 12,
    contentPadding: _padding,
    titleTextStyle: type.bodyLarge?.copyWith(
      fontSize: AppTheme.actionFontSize,
      height: 1.35,
    ),
    subtitleTextStyle: type.bodySmall,
  );

  static ListTileThemeData preferences(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return ListTileTheme.of(context).copyWith(
      shape: _shape,
      minTileHeight: height,
      minVerticalPadding: vertical,
      minLeadingWidth: iconSize,
      horizontalTitleGap: 12,
      contentPadding: _padding,
      titleTextStyle: type.bodyLarge?.copyWith(
        color: context.palette.ink,
        fontSize: AppTheme.actionFontSize,
        height: 1.4,
        fontWeight: FontWeight.w500,
      ),
      subtitleTextStyle: type.bodySmall,
    );
  }

  static ListTileThemeData destination(
    BuildContext context, {
    required bool selected,
    required bool enabled,
  }) {
    final p = context.palette;
    return ListTileTheme.of(context).copyWith(
      minTileHeight: isDesktop ? 46 : 60,
      minVerticalPadding: 10,
      minLeadingWidth: iconSize,
      horizontalTitleGap: 12,
      contentPadding: _padding,
      titleTextStyle: Theme.of(context).textTheme.titleMedium?.copyWith(
        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
        color: selected ? p.accentDeep : (enabled ? p.ink : p.muted),
      ),
    );
  }

  static TextStyle? fieldLabel(BuildContext context) => Theme.of(context)
      .textTheme
      .titleMedium
      ?.copyWith(
        fontSize: AppTheme.actionFontSize,
        fontWeight: FontWeight.w500,
      );

  static TextStyle? heading(BuildContext context) =>
      Theme.of(context).textTheme.titleMedium
          ?.copyWith(color: context.palette.accentDeep);
}
