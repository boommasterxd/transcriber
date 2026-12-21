import 'package:material_ui/material_ui.dart';

import '../../core/fade_edges.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import 'app_scaffold.dart';
import 'dialog_heading.dart';
import 'hover_group.dart';

/// Honor the app's motion preference while keeping Material's default timing.
AnimationStyle? materialDialogMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ? AnimationStyle.noAnimation : null;

Future<bool> showDecision(
  BuildContext context,
  AppDialog dialog, {
  bool barrierDismissible = true,
  bool useRootNavigator = true,
}) async =>
    await showDialog<bool>(
      context: context,
      animationStyle: AppTheme.overlayMotion(context),
      barrierDismissible: barrierDismissible,
      useRootNavigator: useRootNavigator,
      builder: (_) => dialog,
    ) ??
    false;

/// Scroll the whole decision on short screens, including the actions when
/// large print leaves too little room for a separate, fixed footer.
class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    required this.title,
    required this.symbol,
    required this.labels,
    this.content,
    this.destructive = false,
  });

  final String title;
  final Widget symbol;
  final ({String cancel, String confirm}) labels;
  final Widget? content;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final type = Theme.of(context).textTheme;
    return DialogFrame(
      maxWidth: 420,
      children: [
        DialogHeading(Text(title), symbol: symbol, destructive: destructive),
        if (content != null) ...[
          const SizedBox(height: 14),
          DefaultTextStyle(
            style: type.bodyLarge!.copyWith(color: p.body, height: 1.4),
            child: content!,
          ),
        ],
        const SizedBox(height: 22),
        DecisionActions.confirm(
          context,
          labels: labels,
          destructive: destructive,
        ),
      ],
    );
  }
}

/// The caller removes this route once the blocking operation finishes.
class AppProgressDialogRoute extends DialogRoute<void> {
  AppProgressDialogRoute({
    required super.context,
    required String label,
    required IconData icon,
    bool destructive = false,
  }) : super(
         // Direct routes bypass showDialog's theme lookup.
         barrierColor:
             DialogTheme.of(context).barrierColor ?? AppPalette.modalBarrier,
         barrierDismissible: false,
         animationStyle: materialDialogMotion(context),
         builder: (_) => PopScope(
           canPop: false,
           child: DialogFrame(
             maxWidth: 420,
             children: [
               DialogHeading.progress(
                 label,
                 icon: icon,
                 destructive: destructive,
               ),
             ],
           ),
         ),
       );
}

typedef DialogChoice = ({String label, VoidCallback? onPressed});

/// Keep the primary action last. A longer label can borrow space from its
/// neighbours before the row switches to a full-width column.
class DecisionActions extends StatelessWidget {
  const DecisionActions({
    super.key,
    required this.actions,
    this.pendingLabels,
    this.destructive = false,
  }) : assert(actions.length > 0),
       assert(pendingLabels == null || pendingLabels.length == actions.length);

  factory DecisionActions.confirm(
    BuildContext context, {
    required ({String cancel, String confirm}) labels,
    bool destructive = false,
  }) {
    void close(bool accepted) {
      if (ModalRoute.isCurrentOf(context) == true) {
        Navigator.of(context).pop(accepted);
      }
    }

    return DecisionActions(
      destructive: destructive,
      actions: [
        (label: labels.cancel, onPressed: () => close(false)),
        (label: labels.confirm, onPressed: () => close(true)),
      ],
    );
  }

  final List<DialogChoice> actions;

  /// Measure the original labels so a pending operation keeps its button layout.
  final List<String>? pendingLabels;
  final bool destructive;
  static const _gap = 10.0;

  @override
  Widget build(BuildContext context) {
    final style = AppButtons.decisionLabel(context);
    final buttons = [
      for (var i = 0; i < actions.length; i++) _button(context, style, i),
    ];
    if (buttons.length == 1) return buttons.single;
    final widths = [
      for (final action in actions) _width(context, style, action.label),
    ];
    return HoverGroup(
      child: LayoutBuilder(
        builder: (_, bounds) => _layout(bounds.maxWidth, widths, buttons),
      ),
    );
  }

  Widget _layout(double width, List<double> minimum, List<Widget> buttons) {
    final available = width - _gap * (buttons.length - 1);
    final spare = available - minimum.reduce((a, b) => a + b);
    if (spare < 0) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: buttons,
      );
    }
    final share = available / buttons.length;
    final equal = minimum.every((value) => value <= share);
    return Row(
      spacing: _gap,
      children: [
        for (var i = 0; i < buttons.length - 1; i++)
          SizedBox(
            width: equal ? share : minimum[i] + spare / buttons.length,
            child: buttons[i],
          ),
        Expanded(child: buttons.last),
      ],
    );
  }

  double _width(BuildContext context, TextStyle style, String label) {
    final width =
        TextPainter.computeWidth(
          text: TextSpan(text: label, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.localeOf(context),
          maxLines: 1,
        ).ceilToDouble() +
        2 * AppButtons.decisionInset;
    return width < AppTheme.controlExtent ? AppTheme.controlExtent : width;
  }

  Widget _button(BuildContext context, TextStyle style, int index) {
    final choice = actions[index];
    final label = Text(choice.label, textAlign: TextAlign.center);
    final pending = pendingLabels?[index];
    return HoverTarget.pill(
      child: TextButton(
        onPressed: choice.onPressed,
        style: context.palette.decisionAction(
          style,
          primary: index == actions.length - 1,
          destructive: destructive,
        ),
        // Keep the line count of a wrapped label at large text scales.
        child: pending == null
            ? label
            : IndexedStack(
                alignment: Alignment.center,
                index: 1,
                children: [
                  label,
                  Text(pending, textAlign: TextAlign.center),
                ],
              ),
      ),
    );
  }
}

class DialogFrame extends StatelessWidget {
  const DialogFrame({
    required this.maxWidth,
    required this.children,
    super.key,
  });

  final double maxWidth;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Dialog(
    constraints: BoxConstraints(maxWidth: maxWidth),
    child: AppModalSurface(
      child: FadingScrollView(
        padding: const EdgeInsets.all(AppTheme.gutter),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}
