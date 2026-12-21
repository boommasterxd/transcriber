import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/platform.dart';
import '../../core/theme/app_accent.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/hover_icon.dart';
import 'glass.dart';
import 'hover_group.dart';
import 'motion.dart';
import 'motion_transition.dart';
import 'pressable_scale.dart';
import 'selection_track.dart';

/// Primary accent pill button with optional leading/trailing icon.
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.trailingIcon,
    this.compact = false,
  }) : liveRegion = false;

  /// Announces label changes while an action is in progress.
  const PillButton.status({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.compact = false,
  }) : trailingIcon = null,
       liveRegion = true;

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final IconData? trailingIcon;
  final bool compact;
  final bool liveRegion;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final enabled = onTap != null;
    final fg = enabled ? palette.onButtonFill : palette.muted;
    return PressableScale(
      liveRegion: liveRegion,
      action: (
        label: label,
        onActivate: onTap,
        focusBorderRadius: BorderRadius.circular(AppTheme.radiusPill),
        selected: null,
        inMutuallyExclusiveGroup: false,
      ),
      child: AnimatedContainer(
        duration: AppTheme.motion(context),
        curve: AppMotion.fade,
        constraints: BoxConstraints(
          minHeight: compact ? AppTheme.controlExtent : AppTheme.actionHeight,
        ),
        padding: AppTheme.actionPadding,
        decoration: palette.buttonSurface(filled: enabled),
        child: MotionSwap(
          value: (label, liveRegion && !enabled, icon, trailingIcon),
          child: PillLabel(
            label,
            color: fg,
            indicator: liveRegion && !enabled ? const BusyDots() : null,
            icon: icon,
            trailingIcon: trailingIcon,
          ),
        ),
      ),
    );
  }
}

/// Shared foreground for action buttons and non-interactive progress pills.
class PillLabel extends StatelessWidget {
  const PillLabel(
    this.label, {
    super.key,
    required this.color,
    this.indicator,
    this.icon,
    this.trailingIcon,
  });

  final String label;
  final Color color;
  final Widget? indicator;
  final IconData? icon;
  final IconData? trailingIcon;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      if (indicator case final progress?) ...[
        progress,
        const SizedBox(width: 9),
      ] else if (icon != null) ...[
        MotionIcon(icon, color: color, size: isDesktop ? 16 : 19),
        const SizedBox(width: 9),
      ],
      Flexible(child: _buttonLabel()),
      if (trailingIcon != null) ...[
        const SizedBox(width: 9),
        MotionIcon(trailingIcon, color: color, size: isDesktop ? 16 : 19),
      ],
    ],
  );

  Widget _buttonLabel() {
    final text = Text(
      label,
      textAlign: TextAlign.center,
      style: AppButtons.label(color),
    );
    return label.contains(' ')
        ? text
        : FittedBox(fit: BoxFit.scaleDown, child: text);
  }
}

/// Circular surface button (back, settings, share, close).
class IconCircleButton extends StatelessWidget {
  const IconCircleButton({
    super.key,
    required this.icon,
    this.semanticLabel,
    this.busyLabel,
    required this.onTap,
  });

  final IconData icon;
  final String? semanticLabel;
  final String? busyLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final strings = AppStrings.of(
      Localizations.localeOf(context).languageCode == 'de'
          ? AppLanguage.de
          : AppLanguage.en,
    );
    final label =
        semanticLabel ??
        switch (icon) {
          AppIcons.x => strings.actionClose,
          AppIcons.chevronLeft => strings.actionBack,
          AppIcons.trash2 => strings.actionDelete,
          AppIcons.settings => strings.setTitle,
          _ => strings.actionClose,
        };
    return Semantics(
      liveRegion: busyLabel != null,
      label: busyLabel,
      child: Tooltip(
        message: label,
        child: PressableScale(
          action: (
            label: label,
            onActivate: onTap,
            focusBorderRadius: BorderRadius.circular(AppTheme.radiusPill),
            selected: null,
            inMutuallyExclusiveGroup: false,
          ),
          pressedScale: 0.95,
          child: SizedBox.square(
            dimension: AppTheme.controlExtent,
            child: GlassSurface(
              child: MotionSwap(
                value: (icon, busyLabel),
                child: busyLabel != null
                    ? const Center(child: BusyDots())
                    : MotionIcon.action(
                        icon,
                        size: AppTheme.toolbarIconSize,
                        color: palette.ink,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Selectable accent color swatches that wrap on narrow screens.
class AccentSwatches extends StatelessWidget {
  const AccentSwatches({
    super.key,
    required this.selected,
    required this.onSelected,
    required this.strings,
  });

  final AppAccent selected;
  final ValueChanged<AppAccent> onSelected;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) => Semantics(
    label: strings.accentC,
    container: true,
    child: HoverGroup(child: LayoutBuilder(builder: _swatches)),
  );

  Widget _swatches(BuildContext context, BoxConstraints bounds) {
    const gap = 8.0;
    const side = kMinInteractiveDimension;
    final count = AppAccent.values.length;
    final spare = bounds.maxWidth - count * side;
    // Keep full touch targets and balance two rows on compact phones.
    final columns = spare < 0
        ? ((bounds.maxWidth + gap) / (side + gap)).floor().clamp(
            1,
            (count / 2).ceil(),
          )
        : count;
    final spacing = spare < 0
        ? gap
        : (spare / (count - 1)).floorToDouble().clamp(0.0, gap);
    final direction = Directionality.of(context) == TextDirection.ltr ? 1 : -1;
    final offset = Offset(
      direction * (selected.index % columns) * (side + spacing) / side,
      (selected.index ~/ columns) * (side + gap) / side,
    );
    return SizedBox(
      width: columns * side + (columns - 1) * spacing,
      child: Stack(
        alignment: AlignmentDirectional.topStart,
        children: [
          Wrap(
            spacing: spacing,
            runSpacing: gap,
            children: [for (final accent in AppAccent.values) _swatch(accent)],
          ),
          IgnorePointer(
            child: SelectionSlide(
              key: ValueKey((columns, spacing, direction)),
              offset: offset,
              child: _badge(context.palette),
            ),
          ),
        ],
      ),
    );
  }

  Widget _swatch(AppAccent accent) {
    final size = isDesktop ? 40.0 : 44.0;
    return PressableScale(
      action: (
        label: strings.accentName(accent),
        onActivate: () => onSelected(accent),
        focusBorderRadius: BorderRadius.circular(15),
        selected: accent == selected,
        inMutuallyExclusiveGroup: true,
      ),
      child: SizedBox.square(
        dimension: kMinInteractiveDimension,
        child: Center(
          child: Image.asset(
            'assets/images/launcher/${accent.id}.png',
            width: size,
            height: size,
            excludeFromSemantics: true,
          ),
        ),
      ),
    );
  }

  Widget _badge(AppPalette palette) => SizedBox.square(
    dimension: kMinInteractiveDimension,
    child: Align(
      alignment: AlignmentDirectional.bottomEnd,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.controlFill,
          shape: BoxShape.circle,
          border: palette.badgeBorder,
        ),
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: MotionIcon(
            AppIcons.check,
            color: palette.onControlFill,
            size: 14,
          ),
        ),
      ),
    ),
  );
}
