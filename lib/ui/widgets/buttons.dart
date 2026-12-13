import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_accent.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import 'glass.dart';
import 'keyboard_action_target.dart';
import 'motion.dart';

/// Wraps [child] so it scales down briefly while pressed, providing tactile feedback
/// without an ink ripple. Used by the primary buttons and tappable tiles.
class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    required this.action,
    this.pressedScale = 0.96,
    this.liveRegion = false,
  });

  final Widget child;
  final KeyboardAction action;
  final double pressedScale;
  final bool liveRegion;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;

  void _set(bool v) {
    if (_pressed != v) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardActionTarget(
      action: widget.action,
      liveRegion: widget.liveRegion,
      pressFeedback: (
        onDown: (_) => _set(true),
        onUp: (_) => _set(false),
        onCancel: () => _set(false),
      ),
      child: AnimatedScale(
        scale: _pressed && widget.action.onActivate != null
            ? widget.pressedScale
            : 1,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Primary accent pill button with optional leading/trailing icon.
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.trailingIcon,
    this.height = 54,
  }) : liveRegion = false;

  /// Announces label changes while an action is in progress.
  const PillButton.status({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.height = 54,
  }) : trailingIcon = null,
       liveRegion = true;

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final IconData? trailingIcon;
  final double height;
  final bool liveRegion;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final enabled = onTap != null;
    final fg = enabled ? palette.onAction : palette.muted;
    return PressableScale(
      liveRegion: liveRegion,
      action: (
        label: label,
        onActivate: onTap,
        focusBorderRadius: BorderRadius.circular(AppTheme.radiusPill),
        selected: null,
        inMutuallyExclusiveGroup: false,
      ),
      child: Container(
        constraints: BoxConstraints(minHeight: height),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: enabled ? palette.action : palette.chip,
          borderRadius: BorderRadius.circular(AppTheme.radiusPill),
        ),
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
    required this.onTap,
    this.size = 42,
  });

  final IconData icon;
  final String? semanticLabel;
  final VoidCallback onTap;
  final double size;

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
    return Tooltip(
      message: label,
      child: PressableScale(
        action: (
          label: label,
          onActivate: onTap,
          focusBorderRadius: BorderRadius.circular(size),
          selected: null,
          inMutuallyExclusiveGroup: false,
        ),
        pressedScale: 0.9,
        child: _CircleTouchTarget(
          child: SizedBox(
            width: size,
            height: size,
            child: GlassSurface(
              child: Icon(icon, size: size * 0.51, color: palette.ink),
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
  Widget build(BuildContext context) {
    return Semantics(
      label: strings.accentC,
      container: true,
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 8,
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
          if (selected)
            Positioned(
              right: 0,
              bottom: 0,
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
        ],
      ),
    );
  }
}

class _CircleTouchTarget extends StatelessWidget {
  const _CircleTouchTarget({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(
      minWidth: kMinInteractiveDimension,
      minHeight: kMinInteractiveDimension,
    ),
    child: Center(widthFactor: 1, heightFactor: 1, child: child),
  );
}
