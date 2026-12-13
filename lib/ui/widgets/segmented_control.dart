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
    this.updated = false,
  });
  final Key? key;
  final String label;
  final Widget? icon;
  final String? semanticLabel;
  final bool updated;
}

/// Use full-width rows when enlarged labels no longer fit side by side.
class AnimatedSegmentedControl extends StatelessWidget {
  const AnimatedSegmentedControl({
    super.key,
    required this.options,
    required this.selectedIndex,
    required this.onChanged,
    this.compact = false,
  });

  final List<SegmentOption> options;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      if (compact) return _compactBar(context);
      final labelWidth = _longestLabel(context);
      final slot = (bounds.maxWidth - 8) / options.length;
      final vertical = slot < labelWidth + 14;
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
      painter.text = TextSpan(text: option.label, style: _labelStyle);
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
      liveRegion: option.updated,
      action: (
        label: option.semanticLabel ?? option.label,
        onActivate: () => onChanged(index),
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
        compact: compact,
      ),
    );
  }

  Widget _thumb(BuildContext context) {
    final palette = context.palette;
    final count = options.length;
    final x = count <= 1 ? 0.0 : -1 + 2 * selectedIndex / (count - 1);
    return AnimatedAlign(
      alignment: AlignmentDirectional(x, 0),
      duration: AppTheme.motion(context, 240),
      curve: Curves.easeOutCubic,
      child: FractionallySizedBox(
        widthFactor: 1 / count,
        heightFactor: 1,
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
    );
  }
}

const _labelStyle = TextStyle(
  fontFamily: 'Roboto',
  fontSize: 14,
  fontWeight: FontWeight.w600,
);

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
    if (compact) {
      return SizedBox(
        height: 48,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              option.label,
              style: _labelStyle.copyWith(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? palette.accentDeep : palette.muted,
              ),
            ),
          ),
        ),
      );
    }
    final color = selected ? palette.ink : palette.muted;
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: EdgeInsets.symmetric(horizontal: vertical ? 14 : 4, vertical: 9),
      decoration: BoxDecoration(
        color: vertical && selected ? palette.elevated : null,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        mainAxisAlignment: vertical
            ? MainAxisAlignment.start
            : MainAxisAlignment.center,
        children: [
          if (option.icon != null && showIcon) ...[
            IconTheme.merge(
              data: IconThemeData(size: vertical ? 20 : 15, color: color),
              child: option.icon!,
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            fit: vertical ? FlexFit.tight : FlexFit.loose,
            child: AnimatedDefaultTextStyle(
              duration: AppTheme.motion(context),
              style: _labelStyle.copyWith(
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: color,
              ),
              child: _label(palette),
            ),
          ),
          if (vertical && selected)
            Icon(Icons.check_rounded, color: palette.accentDeep),
        ],
      ),
    );
  }

  Widget _label(AppPalette palette) {
    final label = Text(
      option.label,
      textAlign: vertical ? TextAlign.start : TextAlign.center,
    );
    if (!option.updated) return label;
    return Badge(
      backgroundColor: palette.action,
      alignment: AlignmentDirectional.topEnd,
      offset: const Offset(7, -2),
      child: label,
    );
  }
}
