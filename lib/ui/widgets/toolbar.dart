import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import 'glass.dart';
import 'motion_icons.dart';
import 'motion_transition.dart';

/// The note and window actions use the same surface and hit targets.
class ToolbarGroup extends StatelessWidget {
  const ToolbarGroup(this.children, {super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => GlassSurface(
    child: Material(
      type: MaterialType.transparency,
      child: Row(mainAxisSize: MainAxisSize.min, children: children),
    ),
  );
}

class ToolbarDivider extends StatelessWidget {
  const ToolbarDivider({super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: isDesktop ? 14 : 20,
    child: VerticalDivider(width: 1, color: context.palette.line),
  );
}

class ToolbarAction extends StatelessWidget {
  const ToolbarAction(
    this.icon,
    this.label,
    this.onTap, {
    super.key,
    this.confirmed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool? confirmed;

  @override
  Widget build(BuildContext context) {
    final focus = BorderSide(width: 2, color: context.palette.action);
    return SizedBox.square(
      dimension: AppTheme.controlExtent,
      child: IconButton(
        tooltip: label,
        onPressed: onTap,
        iconSize: AppTheme.toolbarIconSize,
        style: ButtonStyle(
          side: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.focused) ? focus : BorderSide.none,
          ),
        ),
        icon: confirmed == null
            ? MotionSwap(value: icon, child: Icon(icon))
            : CheckStroke(
                checked: confirmed!,
                size: AppTheme.toolbarIconSize,
                color: context.palette.mintInk,
                unchecked: Icon(icon),
              ),
      ),
    );
  }
}
