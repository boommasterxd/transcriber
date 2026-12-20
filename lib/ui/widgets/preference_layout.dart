import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/hover_icon.dart';
import 'hover_group.dart';
import 'keyboard_action_target.dart';
import 'selection_track.dart';
import 'surfaces.dart';

/// Follow the tile's controller, including keyboard and restored expansion.
class PreferenceChevron extends StatelessWidget {
  const PreferenceChevron({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = ExpansibleController.of(context);
    return ListenableBuilder(
      listenable: controller,
      child: const MotionIcon(AppIcons.chevronDown, size: 20),
      builder: (context, child) => AnimatedRotation(
        turns: controller.isExpanded ? .5 : 0,
        duration: AppTheme.motion(
          context,
          controller.isExpanded ? AppMotion.expand : AppMotion.collapse,
        ),
        curve: AppMotion.travel,
        child: child,
      ),
    );
  }
}

/// Use one card per group in setup and settings. Embedded rows, navigation
/// and dialog content can reuse the row metrics without another surface.
class PreferenceLayout extends StatelessWidget {
  const PreferenceLayout({super.key, required this.child}) : _card = false;
  const PreferenceLayout.card({super.key, required this.child}) : _card = true;

  final Widget child;
  final bool _card;

  static double get inset => AppRows.inset;
  static double get pageInset => isDesktop ? AppTheme.desktopInset : 10;
  static double get contentWidth => isDesktop ? 648 : AppTheme.readingWidth;
  static double get rowHeight => AppRows.height;
  static double get vertical => AppRows.vertical;
  // Reserve the same trailing edge when the icon itself is a separate button.
  static EdgeInsetsDirectional get actionPadding =>
      EdgeInsetsDirectional.only(start: inset, end: isDesktop ? 10 : 2);
  static EdgeInsets get padding =>
      EdgeInsets.symmetric(horizontal: inset, vertical: vertical);
  // Row targets already include most of a card's content inset.
  static EdgeInsets get cardPadding => EdgeInsets.symmetric(
    horizontal: AppTheme.cardInset - inset,
    vertical: AppTheme.cardInset - vertical,
  );
  static BorderRadius get radius => AppTheme.preferenceRadius;

  static Widget focus(Widget row, {bool enabled = true}) =>
      RowFocusOutline(radius: radius, enabled: enabled, child: row);

  static Widget? caption(Widget? text) => text == null
      ? null
      : Padding(padding: const EdgeInsets.only(top: 4), child: text);

  @override
  Widget build(BuildContext context) {
    final rows = ListTileTheme(
      data: AppRows.preferences(context),
      child: Material(type: MaterialType.transparency, child: child),
    );
    return HoverGroup.section(
      context,
      _card ? SurfaceCard(padding: cardPadding, child: rows) : rows,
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
  Widget build(BuildContext context) => KeyboardActionTarget.row(
    radius: PreferenceLayout.radius,
    onTap: onTap,
    child: ListTile(
      leading: leading,
      title: title,
      subtitle: PreferenceLayout.caption(subtitle),
      trailing: trailing,
      enabled: onTap != null,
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
    final active = selected || onTap != null;
    final style = AppRows.destination(
      context,
      selected: selected,
      enabled: active,
    );
    return KeyboardActionTarget(
      action: (
        label: title,
        onActivate: onTap,
        focusBorderRadius: PreferenceLayout.radius,
        selected: selected,
        inMutuallyExclusiveGroup: false,
      ),
      child: SelectionTarget(
        selected: selected,
        radius: PreferenceLayout.radius,
        child: ListTileTheme(
          data: style,
          child: ListTile(
            leading: leading,
            title: Text(title, style: style.titleTextStyle),
            trailing: showArrow
                ? const PreferenceIcon(AppIcons.chevronRight)
                : null,
            selected: selected,
            enabled: active,
          ),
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
              child: Text(label, style: AppRows.fieldLabel(context)),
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

/// Align group headings with the content of the card below.
class PreferenceHeading extends StatelessWidget {
  const PreferenceHeading(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      AppTheme.cardInset,
      AppTheme.groupGap,
      AppTheme.cardInset,
      AppTheme.rowGap,
    ),
    child: Semantics(
      header: true,
      child: Text(text, style: AppRows.heading(context)),
    ),
  );
}

/// The glyph has a small optical inset, like the track inside a switch.
/// The enclosing row owns pointer, keyboard and accessibility activation.
class PreferenceIcon extends StatelessWidget {
  const PreferenceIcon(this.icon, {this.color, this.hoverColor, super.key});

  final IconData icon;
  final Color? color;
  final Color? hoverColor;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(end: 2),
    child: MotionIcon.action(
      icon,
      size: AppRows.iconSize,
      color: color ?? context.palette.muted,
      hoverColor: hoverColor,
    ),
  );
}
