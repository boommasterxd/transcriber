import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import 'keyboard_action_target.dart';

class SegmentOption {
  const SegmentOption(
    this.label, {
    this.key,
    this.icon,
    this.semanticLabel,
    this.hasUpdate = false,
    this.enabled = true,
  });
  final bool enabled;
  final Key? key;
  final String label;
  final Widget? icon;
  final String? semanticLabel;
  final bool hasUpdate;
}

/// Use full-width rows when enlarged labels no longer fit side by side.
class AnimatedSegmentedControl extends StatelessWidget {
  const AnimatedSegmentedControl({
    super.key,
    required this.options,
    required this.selectedIndex,
    required this.onChanged,
    this.compact = false,
    this.keepIcons = false,
  });

  final List<SegmentOption> options;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final bool compact;
  final bool keepIcons;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: LayoutBuilder(
      builder: (context, bounds) {
        final labelWidth = _longestLabel(context);
        final slot = (bounds.maxWidth - 8) / options.length;
        if (compact && slot >= labelWidth + 12) return _compactBar(context);
        final vertical = slot < labelWidth + (keepIcons ? 36 : 14);
        final showIcons = vertical || slot >= labelWidth + 36;
        final palette = context.palette;
        return DecoratedBox(
          decoration: BoxDecoration(
            color: palette.chip,
            borderRadius: BorderRadius.circular(
              vertical ? 22 : AppTheme.radiusPill,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: vertical
                ? Column(
                    children: [
                      for (int i = 0; i < options.length; i++)
                        _choice(i, vertical: true, showIcon: showIcons),
                    ],
                  )
                : Stack(
                    children: [
                      Positioned.fill(child: _thumb(context)),
                      Row(
                        children: [
                          for (int i = 0; i < options.length; i++)
                            Expanded(
                              child: _choice(
                                i,
                                vertical: false,
                                showIcon: showIcons,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
          ),
        );
      },
    ),
  );

  /// Abbreviations keep their full touch targets outside the visual track.
  Widget _compactBar(BuildContext context) {
    final palette = context.palette;
    return Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          top: 6,
          bottom: 6,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: palette.isDark ? palette.chip : palette.surface,
              borderRadius: BorderRadius.circular(AppTheme.radiusPill),
            ),
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: _thumb(context),
            ),
          ),
        ),
        Row(
          children: [
            for (var i = 0; i < options.length; i++)
              Expanded(child: _choice(i, vertical: false, showIcon: false)),
          ],
        ),
      ],
    );
  }

  double _longestLabel(BuildContext context) {
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    );
    double width = 0;
    for (final option in options) {
      painter.text = TextSpan(
        text: option.label,
        style: compact ? _compactLabelStyle : _labelStyle,
      );
      painter.layout();
      if (painter.width > width) width = painter.width;
    }
    painter.dispose();
    return width;
  }

  Widget _choice(int index, {required bool vertical, required bool showIcon}) {
    final selected = index == selectedIndex;
    final option = options[index];
    return KeyboardActionTarget(
      key: option.key,
      liveRegion: option.hasUpdate,
      action: (
        label: option.semanticLabel ?? option.label,
        onActivate: option.enabled ? () => onChanged(index) : null,
        focusBorderRadius: BorderRadius.circular(
          vertical ? 18 : AppTheme.radiusPill,
        ),
        selected: selected,
        inMutuallyExclusiveGroup: true,
      ),
      child: _Segment(
        option: option,
        selected: selected,
        vertical: vertical,
        showIcon: showIcon,
        compact: compact && !vertical,
      ),
    );
  }

  Widget _thumb(BuildContext context) {
    final palette = context.palette;
    final count = options.length;
    final dx = Directionality.of(context) == TextDirection.ltr ? 1.0 : -1.0;
    return Align(
      key: ValueKey(count),
      alignment: AlignmentDirectional.centerStart,
      child: FractionallySizedBox(
        widthFactor: 1 / count,
        heightFactor: 1,
        child: AnimatedSlide(
          offset: Offset(selectedIndex * dx, 0),
          duration: AppTheme.motion(context, 270),
          curve: AppMotion.travel,
          child: RepaintBoundary(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: palette.elevated,
                borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                boxShadow: [
                  BoxShadow(
                    color: palette.shadow,
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _labelStyle = TextStyle(
  fontFamily: 'Roboto',
  fontSize: 14,
  fontWeight: FontWeight.w600,
);
final _compactLabelStyle = _labelStyle.copyWith(fontSize: 13);

class _Segment extends StatelessWidget {
  const _Segment({
    required this.option,
    required this.selected,
    required this.vertical,
    required this.showIcon,
    required this.compact,
  });

  final SegmentOption option;
  final bool selected;
  final bool vertical;
  final bool showIcon;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    if (compact) return _compact(context, palette);
    final color = option.enabled
        ? palette.ink
        : palette.muted.withValues(alpha: 0.62);
    final row = _row(context, option.hasUpdate ? palette.accentDeep : color);
    if (!vertical) {
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
          child: row,
        ),
      );
    }
    return AnimatedContainer(
      duration: AppTheme.motion(context, 180),
      curve: AppMotion.travel,
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: selected
            ? palette.elevated
            : palette.elevated.withValues(alpha: 0),
        borderRadius: BorderRadius.circular(18),
      ),
      child: row,
    );
  }

  Widget _compact(BuildContext context, AppPalette palette) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      child: Center(
        heightFactor: 1,
        child: AnimatedDefaultTextStyle(
          curve: AppMotion.fade,
          duration: AppTheme.motion(context, 160),
          style: _compactLabelStyle.copyWith(
            color: option.enabled && selected
                ? palette.accentDeep
                : palette.muted,
          ),
          child: Text(option.label),
        ),
      ),
    ),
  );

  Widget _row(BuildContext context, Color ink) {
    final muted = MediaQuery.highContrastOf(context) ? .85 : .68;
    // Keep icon and glyph layout still while the selection thumb slides.
    return AnimatedOpacity(
      curve: AppMotion.fade,
      opacity: selected || option.hasUpdate || !option.enabled ? 1 : muted,
      duration: AppTheme.motion(context),
      child: Row(
        mainAxisAlignment: vertical
            ? MainAxisAlignment.start
            : MainAxisAlignment.center,
        children: [
          if (option.icon != null && showIcon) ...[
            IconTheme.merge(
              data: IconThemeData(size: vertical ? 20 : 15, color: ink),
              child: option.icon!,
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            fit: vertical ? FlexFit.tight : FlexFit.loose,
            child: _label(context, ink),
          ),
          if (vertical)
            AnimatedOpacity(
              curve: AppMotion.fade,
              opacity: selected ? 1 : 0,
              duration: AppTheme.motion(context, 150),
              child: Icon(
                Icons.check_rounded,
                color: context.palette.accentDeep,
              ),
            ),
        ],
      ),
    );
  }

  Widget _label(BuildContext context, Color ink) {
    final text = Text(
      option.label,
      style: _labelStyle.copyWith(color: ink),
      textAlign: vertical ? TextAlign.start : TextAlign.center,
    );
    if (!option.hasUpdate) return text;
    // Paint in the label's margin so the text and thumb never move.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        text,
        PositionedDirectional(
          end: -9,
          top: 1,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: AppTheme.motion(context, 420),
            curve: const Interval(.18, 1, curve: AppMotion.enter),
            builder: (_, scale, child) =>
                Transform.scale(scale: scale, child: child),
            child: DecoratedBox(
              decoration: BoxDecoration(color: ink, shape: BoxShape.circle),
              child: const SizedBox.square(dimension: 6),
            ),
          ),
        ),
      ],
    );
  }
}
