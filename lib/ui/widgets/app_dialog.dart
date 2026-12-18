import 'package:material_ui/material_ui.dart';

import '../../core/fade_edges.dart';
import '../../core/platform.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import 'dialog_heading.dart';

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

  void _close(BuildContext context, bool accepted) {
    if (ModalRoute.isCurrentOf(context) != true) return;
    Navigator.of(context).pop(accepted);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final type = Theme.of(context).textTheme;
    return DialogFrame(
      maxWidth: 420,
      children: [
        _heading(context),
        if (content != null) ...[
          const SizedBox(height: 14),
          DefaultTextStyle(
            style: type.bodyLarge!.copyWith(color: p.body, height: 1.4),
            child: content!,
          ),
        ],
        const SizedBox(height: 22),
        _actions(context),
      ],
    );
  }

  Widget _heading(BuildContext context) {
    final p = context.palette;
    return DialogHeading(
      Row(
        children: [
          ExcludeSemantics(
            child: CircleAvatar(
              radius: 21,
              backgroundColor: destructive ? p.coralSoft : p.accentSoft,
              foregroundColor: destructive ? p.coralInk : p.accentDeep,
              child: IconTheme.merge(
                data: const IconThemeData(size: 23),
                child: symbol,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Semantics(
              header: true,
              namesRoute: true,
              child: Text(title, style: Theme.of(context).textTheme.titleLarge),
            ),
          ),
        ],
      ),
    );
  }

  Widget _actions(BuildContext context) {
    final p = context.palette;
    final (:cancel, :confirm) = labels;
    final back = _button(context, cancel, p.chip, p.ink, false);
    final accept = _button(
      context,
      confirm,
      destructive ? p.coralInk : p.action,
      destructive ? p.onCoralInk : p.onAction,
      true,
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        final size = MediaQuery.textScalerOf(context).scale(15);
        final length = confirm.length > cancel.length
            ? confirm.length
            : cancel.length;
        if (bounds.maxWidth < size * (length * 1.1 + 3.5)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [back, const SizedBox(height: 8), accept],
          );
        }
        return Row(
          children: [
            Expanded(child: back),
            const SizedBox(width: 10),
            Expanded(child: accept),
          ],
        );
      },
    );
  }

  Widget _button(
    BuildContext context,
    String label,
    Color bg,
    Color fg,
    bool accepted,
  ) => TextButton(
    onPressed: () => _close(context, accepted),
    style: TextButton.styleFrom(
      minimumSize: AppTheme.controlSize,
      foregroundColor: fg,
      backgroundColor: bg,
      shape: const StadiumBorder(),
      padding: EdgeInsets.symmetric(
        horizontal: 12,
        vertical: isDesktop ? 7 : 12,
      ),
      textStyle: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontSize: isDesktop ? 14 : 15),
    ),
    child: Text(label, textAlign: TextAlign.center),
  );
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
    clipBehavior: Clip.antiAlias,
    child: FadingScrollView(
      color: DialogTheme.of(context).backgroundColor,
      padding: const EdgeInsets.all(AppTheme.gutter),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}
