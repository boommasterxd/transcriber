import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/hover_icon.dart';
import 'glass.dart';
import 'hover_group.dart';
import 'motion_icons.dart';
import 'motion_transition.dart';
import 'pressable_scale.dart';

/// The note and window actions use the same surface and hit targets.
class ToolbarGroup extends StatelessWidget {
  const ToolbarGroup(this.children, {super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: GlassSurface(
      child: Material(
        type: MaterialType.transparency,
        child: HoverGroup(
          child: Row(mainAxisSize: MainAxisSize.min, children: children),
        ),
      ),
    ),
  );
}

class ToolbarDivider extends StatelessWidget {
  const ToolbarDivider({super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: isDesktop ? 14 : 20,
    child: const VerticalDivider(width: 1),
  );
}

class ToolbarAction extends StatelessWidget {
  const ToolbarAction(
    this.icon,
    this.label,
    this.onTap, {
    super.key,
    this.confirmed,
    this.hoverColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool? confirmed;
  final Color? hoverColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final ink = onTap == null ? colors.disabledInk : colors.muted;
    final size = AppTheme.toolbarIconSize;
    final glyph = MotionIcon.action(
      icon,
      color: ink,
      size: size,
      hoverColor: onTap == null ? null : hoverColor,
    );
    return Tooltip(
      message: label,
      child: PressableScale(
        action: (
          label: label,
          onActivate: onTap,
          focusBorderRadius: BorderRadius.circular(AppTheme.radiusPill),
          selected: null,
          inMutuallyExclusiveGroup: false,
        ),
        pressedScale: .92,
        child: SizedBox.square(
          dimension: AppTheme.controlExtent,
          child: Center(
            child: confirmed == null
                ? MotionSwap(value: icon, child: glyph)
                : CheckStroke(
                    checked: confirmed!,
                    size: size,
                    color: context.palette.mintInk,
                    unchecked: glyph,
                  ),
          ),
        ),
      ),
    );
  }
}
