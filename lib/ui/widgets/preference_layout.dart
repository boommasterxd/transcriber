import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import 'keyboard_action_target.dart';

/// Shared by setup, settings and preference dialogs. Rows live on the page;
/// only the active destination and interactive states paint a background.
class PreferenceLayout extends StatelessWidget {
  const PreferenceLayout({super.key, required this.child});

  final Widget child;

  static double get inset => isDesktop ? AppTheme.desktopInset : 12;
  static double get contentWidth => isDesktop ? 648 : AppTheme.readingWidth;
  static double get rowHeight => isDesktop ? 54 : 60;
  static double get navigationHeight => isDesktop ? 46 : 60;
  static double get vertical => isDesktop ? 14 : 16;
  // Reserve the same trailing edge when the icon itself is a separate button.
  static EdgeInsetsDirectional get actionPadding =>
      EdgeInsetsDirectional.only(start: inset, end: isDesktop ? 10 : 2);
  static EdgeInsets get padding =>
      EdgeInsets.symmetric(horizontal: inset, vertical: vertical);
  static BorderRadius get radius => BorderRadius.circular(isDesktop ? 10 : 14);

  static Widget focus(Widget row) =>
      RowFocusOutline(radius: radius, child: row);

  static Widget? caption(Widget? text) => text == null
      ? null
      : Padding(padding: const EdgeInsets.only(top: 4), child: text);

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return ListTileTheme.merge(
      shape: RoundedRectangleBorder(borderRadius: radius),
      minTileHeight: rowHeight,
      minVerticalPadding: vertical,
      minLeadingWidth: isDesktop ? 20 : 24,
      horizontalTitleGap: 12,
      contentPadding: EdgeInsets.symmetric(horizontal: inset),
      titleTextStyle: type.bodyLarge?.copyWith(
        color: context.palette.ink,
        fontSize: AppTheme.actionFontSize,
        height: 1.4,
        fontWeight: FontWeight.w500,
      ),
      subtitleTextStyle: type.bodySmall,
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

/// A single, full-width action. Leading and trailing widgets illustrate the
/// action. Independent controls need their own focus and semantics instead.
class PreferenceTile extends StatelessWidget {
  const PreferenceTile({
    super.key,
    required this.title,
    required this.onTap,
    this.leading,
    this.subtitle,
    this.trailing,
  });

  final Widget title;
  final VoidCallback? onTap;
  final Widget? leading;
  final Widget? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => PreferenceLayout.focus(
    ListTile(
      leading: leading,
      title: title,
      subtitle: PreferenceLayout.caption(subtitle),
      trailing: trailing,
      onTap: onTap,
    ),
  );
}

/// One destination style for the setup steps and the settings menu.
class PreferenceDestination extends StatelessWidget {
  const PreferenceDestination({
    super.key,
    required this.title,
    required this.leading,
    required this.selected,
    required this.onTap,
    this.showArrow = false,
  });

  final String title;
  final Widget? leading;
  final bool selected;
  final VoidCallback? onTap;
  final bool showArrow;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final active = selected || onTap != null;
    final color = selected ? p.accentDeep : (active ? p.ink : p.muted);
    return PreferenceLayout.focus(
      Material(
        color: selected ? p.accentSoft : Colors.transparent,
        borderRadius: PreferenceLayout.radius,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          minTileHeight: PreferenceLayout.navigationHeight,
          minVerticalPadding: 10,
          minLeadingWidth: isDesktop ? 20 : 24,
          horizontalTitleGap: 12,
          contentPadding: EdgeInsets.symmetric(
            horizontal: PreferenceLayout.inset,
          ),
          leading: leading,
          title: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: color,
            ),
          ),
          trailing: showArrow
              ? const PreferenceIcon(AppIcons.chevronRight)
              : null,
          selected: selected,
          enabled: active,
          onTap: onTap,
        ),
      ),
    );
  }
}

/// Keep paired controls in one column on tablets and desktops. The labels
/// move above their controls if the pane is narrow or text is enlarged.
class PreferenceField extends StatelessWidget {
  const PreferenceField({
    super.key,
    required this.label,
    required this.child,
    this.showStackedLabel = true,
  });

  final String label;
  final Widget child;
  final bool showStackedLabel;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final width = bounds.maxWidth;
      final stacked =
          width < 480 ||
          width < MediaQuery.textScalerOf(context).scale(16) * 31;
      final labelWidth = stacked ? width : width * .36;
      return Flex(
        direction: stacked ? Axis.vertical : Axis.horizontal,
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        spacing: stacked ? 10 : 18,
        children: [
          if (!stacked || showStackedLabel)
            SizedBox(
              width: labelWidth,
              child: Text(
                label,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontSize: AppTheme.actionFontSize,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          SizedBox(
            width: stacked ? width : width - labelWidth - 18,
            child: child,
          ),
        ],
      );
    },
  );
}

/// Match the start of the row labels even when a group has no enclosing card.
class PreferenceHeading extends StatelessWidget {
  const PreferenceHeading(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      PreferenceLayout.inset,
      AppTheme.groupGap,
      PreferenceLayout.inset,
      6,
    ),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(color: context.palette.accentDeep),
      ),
    ),
  );
}

/// The glyph has a small optical inset, like the track inside a switch.
/// The enclosing row owns pointer, keyboard and accessibility activation.
class PreferenceIcon extends StatelessWidget {
  const PreferenceIcon(this.icon, {this.color, super.key});

  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(end: 2),
    child: Icon(
      icon,
      size: isDesktop ? 20 : 24,
      color: color ?? context.palette.muted,
    ),
  );
}
