import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import 'keyboard_action_target.dart';
import 'motion_icons.dart';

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

// The moving selection, focus ring and hover feedback follow the same contour.
BorderRadius get _trackRadius => BorderRadius.circular(isDesktop ? 12 : 16);
BorderRadius get _choiceRadius => BorderRadius.circular(isDesktop ? 9 : 12);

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
        final inset = isDesktop ? 3.0 : 4.0;
        final slot = (bounds.maxWidth - 2 * inset) / options.length;
        if (compact && slot >= labelWidth + 12) return _compactBar(context);
        final vertical = slot < labelWidth + (keepIcons ? 36 : 14);
        final showIcons = vertical || slot >= labelWidth + 36;
        final palette = context.palette;
        return DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: palette.line),
            borderRadius: _trackRadius,
          ),
          child: Padding(
            padding: EdgeInsets.all(inset),
            child: vertical
                ? Column(
                    children: [
                      for (int i = 0; i < options.length; i++)
                        _choice(i, _Layout.vertical, showIcon: showIcons),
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
                                _Layout.horizontal,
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
          top: isDesktop ? 0 : 6,
          bottom: isDesktop ? 0 : 6,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: palette.line),
              borderRadius: _trackRadius,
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
              Expanded(child: _choice(i, _Layout.compact, showIcon: false)),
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

  Widget _choice(int index, _Layout layout, {required bool showIcon}) =>
      _Segment(
        option: options[index],
        selected: index == selectedIndex,
        showIcon: showIcon,
        layout: layout,
        hoverInset: _hoverInset(index, layout),
        onActivate: () => onChanged(index),
      );

  // Keep the entire cell interactive. Tint the selected thumb edge to edge,
  // leaving a small gap when the pointer is over a neighbouring option.
  EdgeInsetsGeometry _hoverInset(int index, _Layout layout) {
    final selected = index == selectedIndex;
    if (layout == _Layout.vertical) return EdgeInsets.zero;
    if (layout == _Layout.horizontal) {
      return EdgeInsets.symmetric(horizontal: selected ? 0 : 2);
    }
    final y = isDesktop ? 3.0 : 9.0;
    return EdgeInsetsDirectional.fromSTEB(
      selected && index > 0 ? 0 : 3,
      y,
      selected && index < options.length - 1 ? 0 : 3,
      y,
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
          duration: AppTheme.motion(context, AppMotion.selection),
          curve: AppMotion.travel,
          child: RepaintBoundary(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: palette.accentSoft,
                borderRadius: _choiceRadius,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _regularLabelStyle = TextStyle(
  fontFamily: AppTheme.fontFamily,
  fontSize: 14,
  fontWeight: FontWeight.w600,
);
final _compactLabelStyle = _regularLabelStyle.copyWith(fontSize: 13);
TextStyle get _labelStyle =>
    isDesktop ? _compactLabelStyle : _regularLabelStyle;

enum _Layout { horizontal, compact, vertical }

class _Segment extends StatefulWidget {
  _Segment({
    required this.option,
    required this.selected,
    required this.showIcon,
    required this.layout,
    required this.hoverInset,
    required this.onActivate,
  }) : super(key: option.key);

  final SegmentOption option;
  final bool selected;
  final bool showIcon;
  final _Layout layout;
  final EdgeInsetsGeometry hoverInset;
  final VoidCallback onActivate;

  @override
  State<_Segment> createState() => _SegmentState();
}

class _SegmentState extends State<_Segment> {
  bool _hovered = false;
  SegmentOption get option => widget.option;
  bool get selected => widget.selected;
  bool get vertical => widget.layout == _Layout.vertical;
  bool get highlighted => option.enabled && _hovered;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final radius = _choiceRadius;
    // A previous touchscreen tap can leave focus highlights in touch mode.
    return MouseRegion(
      cursor: option.enabled ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: KeyboardActionTarget(
        liveRegion: option.hasUpdate,
        action: (
          label: option.semanticLabel ?? option.label,
          onActivate: option.enabled ? widget.onActivate : null,
          focusBorderRadius: radius,
          selected: selected,
          inMutuallyExclusiveGroup: true,
        ),
        child: Stack(
          children: [
            _background(context, palette, radius),
            if (widget.layout == _Layout.compact)
              _compact(context, palette)
            else
              _regular(context, palette),
          ],
        ),
      ),
    );
  }

  Widget _background(
    BuildContext context,
    AppPalette palette,
    BorderRadius radius,
  ) {
    final tint = palette.action.withValues(alpha: highlighted ? .10 : 0);
    return Positioned.fill(
      child: AnimatedContainer(
        margin: widget.hoverInset,
        duration: AppTheme.motion(
          context,
          vertical ? AppMotion.feedback : AppMotion.hover,
        ),
        curve: vertical ? AppMotion.travel : AppMotion.fade,
        decoration: BoxDecoration(
          color: vertical && selected
              ? Color.alphaBlend(tint, palette.accentSoft)
              : tint,
          borderRadius: radius,
        ),
      ),
    );
  }

  Widget _regular(BuildContext context, AppPalette palette) {
    final color = option.enabled
        ? palette.ink
        : palette.muted.withValues(alpha: 0.62);
    return Container(
      constraints: BoxConstraints(minHeight: AppTheme.controlExtent),
      padding: EdgeInsets.symmetric(
        horizontal: vertical ? 14 : 4,
        vertical: isDesktop ? 5 : 9,
      ),
      child: _row(
        context,
        option.hasUpdate || selected ? palette.accentDeep : color,
      ),
    );
  }

  Widget _compact(BuildContext context, AppPalette palette) => ConstrainedBox(
    constraints: BoxConstraints(minHeight: AppTheme.controlExtent),
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: 6, vertical: isDesktop ? 5 : 8),
      child: Center(
        heightFactor: 1,
        child: AnimatedDefaultTextStyle(
          curve: AppMotion.fade,
          duration: AppTheme.motion(context),
          style: _compactLabelStyle.copyWith(
            color: option.enabled && selected
                ? palette.accentDeep
                : highlighted
                ? palette.ink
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
      opacity: selected || highlighted || option.hasUpdate || !option.enabled
          ? 1
          : muted,
      duration: AppTheme.motion(context),
      child: Row(
        mainAxisAlignment: vertical
            ? MainAxisAlignment.start
            : MainAxisAlignment.center,
        children: [
          if (option.icon != null && widget.showIcon) ...[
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
            CheckStroke(
              checked: selected,
              color: context.palette.accentDeep,
              size: 24,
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
            duration: AppTheme.motion(context, AppMotion.expand),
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
