import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_accent.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import 'glass.dart';
import 'motion.dart';
import 'motion_transition.dart';
import 'pressable_scale.dart';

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
  }) : compact = false,
       trailingIcon = null,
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
        duration: AppTheme.motion(context, 180),
        curve: AppMotion.fade,
        constraints: BoxConstraints(
          minHeight: compact ? kMinInteractiveDimension : AppTheme.actionHeight,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: enabled ? palette.buttonFill : palette.chip,
          border: enabled && palette.buttonFill != palette.action
              ? Border.all(color: palette.action)
              : null,
          borderRadius: BorderRadius.circular(AppTheme.radiusPill),
        ),
        child: MotionSwap(
          value: (label, liveRegion && !enabled, icon, trailingIcon),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (liveRegion && !enabled) ...[
                const BusyDots(),
                const SizedBox(width: 9),
              ] else if (icon != null) ...[
                Icon(icon, color: fg, size: 19),
                const SizedBox(width: 9),
              ],
              Flexible(child: _buttonLabel(fg)),
              if (trailingIcon != null) ...[
                const SizedBox(width: 9),
                Icon(trailingIcon, color: fg, size: 19),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buttonLabel(Color color) {
    final text = Text(
      label,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.15,
        color: color,
      ),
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
          Icons.close_rounded => strings.actionClose,
          Icons.arrow_back_ios_new_rounded => strings.actionBack,
          Icons.delete_outline_rounded => strings.actionDelete,
          Icons.settings_outlined => strings.setTitle,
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
            dimension: kMinInteractiveDimension,
            child: GlassSurface(
              child: MotionSwap(
                value: (icon, busyLabel),
                child: busyLabel != null
                    ? const Center(child: BusyDots())
                    : Icon(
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
    child: LayoutBuilder(builder: _swatches),
  );

  Widget _swatches(BuildContext context, BoxConstraints bounds) {
    const gap = 8.0;
    final count = AppAccent.values.length;
    final spare = bounds.maxWidth - count * kMinInteractiveDimension;
    // Keep full touch targets and balance two rows on compact phones.
    final columns = (count / 2).ceil();
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: spare < 0
            ? columns * kMinInteractiveDimension + (columns - 1) * gap
            : bounds.maxWidth,
      ),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: spare < 0
            ? gap
            : (spare / (count - 1)).floorToDouble().clamp(0, gap),
        runSpacing: gap,
        children: [
          for (final accent in AppAccent.values)
            PressableScale(
              action: (
                label: strings.accentName(accent),
                onActivate: () => onSelected(accent),
                focusBorderRadius: BorderRadius.circular(15),
                selected: accent == selected,
                inMutuallyExclusiveGroup: true,
              ),
              child: _IconSwatch(accent: accent, selected: accent == selected),
            ),
        ],
      ),
    );
  }
}

class _IconSwatch extends StatelessWidget {
  const _IconSwatch({required this.accent, required this.selected});

  final AppAccent accent;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SizedBox.square(
      dimension: kMinInteractiveDimension,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Image.asset(
            'assets/images/launcher/${accent.id}.png',
            width: 40,
            height: 40,
            excludeFromSemantics: true,
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: AnimatedScale(
              scale: selected ? 1 : 0,
              duration: AppTheme.motion(context, 195),
              curve: AppMotion.fade,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.action,
                  shape: BoxShape.circle,
                  border: Border.all(color: palette.surface, width: 2),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.check_rounded,
                    color: palette.onAction,
                    size: 13,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
