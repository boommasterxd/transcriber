import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/hover_icon.dart';
import 'buttons.dart';

/// One labelled heading for dialogs and sheets. The symbol is decorative.
class DialogHeading extends StatelessWidget {
  const DialogHeading(
    this.title, {
    super.key,
    required this.symbol,
    this.action,
    this.destructive = false,
    this.closeLabel,
  }) : _progress = false;

  DialogHeading.icon(
    String title, {
    Key? key,
    required IconData icon,
    Widget? action,
  }) : this(Text(title), key: key, symbol: MotionIcon(icon), action: action);

  DialogHeading.progress(
    String label, {
    super.key,
    required IconData icon,
    this.destructive = false,
  }) : title = Text(label),
       symbol = MotionIcon(icon),
       action = null,
       closeLabel = null,
       _progress = true;

  final Widget title;
  final Widget symbol;
  final Widget? action;
  final bool destructive;
  final bool _progress;

  /// Always show a close button when a sheet has its own explicit dismissal.
  final String? closeLabel;

  static const _titleGap = 12.0;
  static const _buttonGap = 8.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: _layout);

  Widget _layout(BuildContext context, BoxConstraints bounds) {
    final controls = _controls(context);
    final extent = controls.isEmpty
        ? AppTheme.dialogMarkExtent
        : AppTheme.dialogSlotExtent;
    final endInset = controls.isEmpty
        ? 0.0
        : (extent - AppTheme.controlExtent) / 2;
    final actionsWidth =
        controls.length * (AppTheme.controlExtent + _buttonGap) + endInset;
    final inlineWidth = bounds.maxWidth - extent - _titleGap - actionsWidth;
    final style = Theme.of(context).textTheme.titleLarge!;
    final word = _wordWidth(context, style, inlineWidth);
    final mark = SizedBox.square(
      dimension: extent,
      child: Center(
        child: _DialogMark(
          symbol,
          destructive: destructive,
          progress: _progress,
        ),
      ),
    );
    final stacked = word > inlineWidth;
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        mark,
        if (stacked)
          const Spacer()
        else ...[
          const SizedBox(width: _titleGap),
          Expanded(child: _inlineLabel(style, extent)),
        ],
        for (final control in controls) ...[
          const SizedBox(width: _buttonGap),
          SizedBox(
            height: extent,
            child: Center(widthFactor: 1, child: control),
          ),
        ],
        if (endInset > 0) SizedBox(width: endInset),
      ],
    );
    if (!stacked) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [row, _wideLabel(style, word, bounds.maxWidth)],
    );
  }

  List<Widget> _controls(BuildContext context) => [
    ?action,
    if (!_progress && (isDesktop || closeLabel != null))
      IconCircleButton(
        icon: AppIcons.x,
        semanticLabel:
            closeLabel ?? MaterialLocalizations.of(context).closeButtonLabel,
        onTap: () => Navigator.of(context).maybePop(),
      ),
  ];

  // Only the label grows when it wraps. Both circles stay at the top.
  Widget _inlineLabel(TextStyle style, double extent) => ConstrainedBox(
    constraints: BoxConstraints(minHeight: extent),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      heightFactor: 1,
      child: _label(style),
    ),
  );

  // Allow wrapping at spaces before scaling an exceptionally long compound.
  Widget _wideLabel(TextStyle style, double word, double width) {
    if (word <= width) return _label(style);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: SizedBox(width: word.ceilToDouble() + 1, child: _label(style)),
    );
  }

  Widget _label(TextStyle style) => Semantics(
    header: true,
    headingLevel: 1,
    namesRoute: true,
    liveRegion: _progress,
    child: DefaultTextStyle(style: style, child: title),
  );

  // Only measure on narrow rows where a compound could break mid-word.
  double _wordWidth(BuildContext context, TextStyle style, double width) {
    final text = title;
    final scaler = MediaQuery.textScalerOf(context);
    if (text is! Text || width >= scaler.scale(style.fontSize!) * 11) return 0;
    final painter = TextPainter(
      text: TextSpan(
        text: text.data,
        style: MediaQuery.boldTextOf(context)
            ? style.copyWith(fontWeight: FontWeight.bold)
            : style,
      ),
      textDirection: Directionality.of(context),
      textScaler: scaler,
      locale: Localizations.localeOf(context),
    )..layout();
    final word = painter.minIntrinsicWidth;
    painter.dispose();
    return word;
  }
}

class _DialogMark extends StatelessWidget {
  const _DialogMark(
    this.symbol, {
    required this.destructive,
    required this.progress,
  });

  final Widget symbol;
  final bool destructive;
  final bool progress;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ink = destructive ? p.coralInk : p.accentDeep;
    final mark = CircleAvatar(
      radius: AppTheme.dialogMarkExtent / 2,
      backgroundColor: destructive ? p.coralSoft : p.accentSoft,
      foregroundColor: ink,
      child: IconTheme.merge(
        data: const IconThemeData(size: 23),
        child: symbol,
      ),
    );
    return ExcludeSemantics(
      child: progress && !MediaQuery.disableAnimationsOf(context)
          ? Stack(
              children: [
                mark,
                Positioned.fill(
                  child: CircularProgressIndicator(strokeWidth: 2, color: ink),
                ),
              ],
            )
          : mark,
    );
  }
}
