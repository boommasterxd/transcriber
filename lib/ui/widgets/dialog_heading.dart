import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import 'buttons.dart';

/// Keeps the dismiss action beside the title even at large text sizes.
class DialogHeading extends StatelessWidget {
  const DialogHeading(this.title, {super.key, this.action});

  final Widget title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    if (!isDesktop && action == null) return title;
    return Row(
      crossAxisAlignment: isDesktop
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        Expanded(
          child: isDesktop
              ? ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: AppTheme.desktopControl,
                  ),
                  child: Align(alignment: Alignment.centerLeft, child: title),
                )
              : title,
        ),
        ?action,
        if (isDesktop) ...[
          const SizedBox(width: 8),
          IconCircleButton(
            icon: AppIcons.x,
            semanticLabel: MaterialLocalizations.of(context).closeButtonLabel,
            onTap: () => Navigator.of(context).maybePop(),
          ),
        ],
      ],
    );
  }
}
