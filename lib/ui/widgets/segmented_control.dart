import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/hover_icon.dart';
import 'hover_group.dart';
import 'keyboard_action_target.dart';
import 'selection_track.dart';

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

double get _choicePadding => isDesktop ? 9 : 12;
const _verticalInset = 14.0;
const _checkSize = 24.0;

/// Use full-width rows when enlarged labels no longer fit side by side.
class AnimatedSegmentedControl extends StatefulWidget {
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
  State<AnimatedSegmentedControl> createState() => _SegmentedControlState();
}

class _SegmentedControlState extends State<AnimatedSegmentedControl> {
  double? _width;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _width = null;
  }

  @override
  void didUpdateWidget(AnimatedSegmentedControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.compact != oldWidget.compact ||
        widget.options.length != oldWidget.options.length ||
        widget.options.indexed.any(
          (item) =>
              item.$2.label != oldWidget.options[item.$1].label ||
              item.$2.hasUpdate != oldWidget.options[item.$1].hasUpdate,
        )) {
      _width = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    // The available slot changes on resize, but label widths depend only on
    // the text, font, direction and scaling. Never measure on hover or travel.
    final labelWidth = _width ??= _longestLabel(context);
    return RepaintBoundary(
      child: HoverGroup(
        child: LayoutBuilder(
          builder: (context, bounds) {
            final inset = _Layout.horizontal.trackPadding;
            final slot = (bounds.maxWidth - 2 * inset) / widget.options.length;
            if (widget.compact && slot >= labelWidth + 18) {
              return _bar(context, _Layout.compact, showIcons: false);
            }
            // Leave room inside the hover contour, including the update dot.
            final space = slot - 2 * _choicePadding - labelWidth;
            if (space >= (widget.keepIcons ? 21 : 0)) {
              return _bar(context, _Layout.horizontal, showIcons: space >= 21);
            }
            return DecoratedBox(
              decoration: context.palette.segmentTrack,
              child: Padding(
                padding: EdgeInsets.all(inset),
                child: _vertical(),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _vertical() => SelectionTrack(
    value: widget.selectedIndex,
    trailing: Padding(
      padding: const EdgeInsetsDirectional.only(end: _verticalInset),
      child: MotionIcon(
        AppIcons.check,
        color: context.palette.accentDeep,
        size: _checkSize,
      ),
    ),
    child: Column(
      children: [
        for (int i = 0; i < widget.options.length; i++)
          SelectionTarget(
            selected: i == widget.selectedIndex,
            radius: AppButtons.segmentRadius,
            child: _choice(i, _Layout.vertical, showIcon: true),
          ),
      ],
    ),
  );

  /// The row determines the hit area. Only the painted track is inset.
  Widget _bar(BuildContext context, _Layout layout, {required bool showIcons}) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          top: layout.trackMargin,
          bottom: layout.trackMargin,
          child: DecoratedBox(
            decoration: context.palette.segmentTrack,
            child: Padding(
              padding: EdgeInsets.all(layout.trackPadding),
              child: _thumb(context),
            ),
          ),
        ),
        Padding(
          padding: layout.rowPadding,
          child: Row(
            children: [
              for (var i = 0; i < widget.options.length; i++)
                Expanded(child: _choice(i, layout, showIcon: showIcons)),
            ],
          ),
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
    for (final option in widget.options) {
      painter.text = TextSpan(
        text: option.label,
        style: widget.compact
            ? AppButtons.compactLabel
            : AppButtons.segmentLabel,
      );
      painter.layout();
      final extent = painter.width + (option.hasUpdate ? 9 : 0);
      if (extent > width) width = extent;
    }
    painter.dispose();
    return width;
  }

  Widget _choice(int index, _Layout layout, {required bool showIcon}) =>
      _Segment(
        option: widget.options[index],
        selected: index == widget.selectedIndex,
        showIcon: showIcon,
        layout: layout,
        hoverInset: _hoverInset(index, layout),
        onActivate: () => widget.onChanged(index),
      );

  // Keep the entire cell interactive. Tint the selected thumb edge to edge,
  // leaving a small gap when the pointer is over a neighbouring option.
  EdgeInsetsGeometry _hoverInset(int index, _Layout layout) {
    final selected = index == widget.selectedIndex;
    if (layout == _Layout.vertical) return EdgeInsets.zero;
    final y = layout.thumbInset;
    if (layout == _Layout.horizontal) {
      return EdgeInsets.symmetric(horizontal: selected ? 0 : 2, vertical: y);
    }
    return EdgeInsetsDirectional.fromSTEB(
      selected && index > 0 ? 0 : 3,
      y,
      selected && index < widget.options.length - 1 ? 0 : 3,
      y,
    );
  }

  Widget _thumb(BuildContext context) {
    final palette = context.palette;
    final count = widget.options.length;
    final dx = Directionality.of(context) == TextDirection.ltr ? 1.0 : -1.0;
    return Align(
      key: ValueKey(count),
      alignment: AlignmentDirectional.centerStart,
      child: FractionallySizedBox(
        widthFactor: 1 / count,
        heightFactor: 1,
        child: SelectionSlide(
          offset: Offset(widget.selectedIndex * dx, 0),
          child: RepaintBoundary(
            child: DecoratedBox(decoration: palette.selectedSegment),
          ),
        ),
      ),
    );
  }
}

enum _Layout {
  horizontal,
  compact,
  vertical;

  double get trackPadding => isDesktop || this == compact ? 3 : 4;

  // A 48 dp touch row paints a 44 dp track, or 36 dp for short labels.
  double get trackMargin => isDesktop ? 0 : (this == compact ? 6 : 2);

  double get _rowInset => isDesktop && this == horizontal ? trackPadding : 0;
  double get thumbInset => trackMargin + trackPadding - _rowInset;

  // Let large type expand the thumb before focus or the update dot overlap it.
  double get labelPadding {
    if (isDesktop) return 5;
    return this == vertical ? 9 : thumbInset + 5;
  }

  EdgeInsets get rowPadding => this == compact
      ? EdgeInsets.zero
      : EdgeInsets.symmetric(horizontal: trackPadding, vertical: _rowInset);
}

class _Segment extends StatelessWidget {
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

  bool get vertical => layout == _Layout.vertical;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return KeyboardActionTarget(
      liveRegion: option.hasUpdate,
      hoverInset: hoverInset.resolve(Directionality.of(context)),
      action: (
        label: option.semanticLabel ?? option.label,
        onActivate: option.enabled ? onActivate : null,
        focusBorderRadius: AppButtons.segmentRadius,
        selected: selected,
        inMutuallyExclusiveGroup: true,
      ),
      child: layout == _Layout.compact
          ? _compact(context, palette)
          : _regular(context, palette),
    );
  }

  Widget _regular(BuildContext context, AppPalette palette) {
    final color = option.enabled ? palette.ink : palette.secondaryDisabled;
    return Container(
      constraints: BoxConstraints(minHeight: AppTheme.controlExtent),
      padding: EdgeInsets.symmetric(
        horizontal: vertical ? _verticalInset : _choicePadding,
        vertical: layout.labelPadding,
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
      padding: EdgeInsets.symmetric(
        horizontal: 9,
        vertical: layout.labelPadding,
      ),
      child: Center(
        heightFactor: 1,
        child: AnimatedDefaultTextStyle(
          curve: AppMotion.fade,
          duration: AppTheme.motion(context),
          style: AppButtons.compactLabel.copyWith(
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
          if (vertical) const SizedBox.square(dimension: _checkSize),
        ],
      ),
    );
  }

  Widget _label(BuildContext context, Color ink) {
    final text = Text(
      option.label,
      style: AppButtons.segmentLabel.copyWith(color: ink),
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
