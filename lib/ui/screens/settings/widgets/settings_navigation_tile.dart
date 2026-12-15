import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_palette.dart';
import '../../../route_motion.dart';
import '../../../widgets/keyboard_action_target.dart';
import '../../../widgets/motion_transition.dart';
import 'settings_page.dart';

/// A destination can replace the adjacent pane or open as its own route.
class SettingsNavigationTile extends StatelessWidget {
  const SettingsNavigationTile({
    super.key,
    required this.title,
    required this.icon,
    required this.page,
    this.selected = false,
  });

  final String title;
  final IconData icon;
  final Widget page;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final pane = SettingsPane.maybeOf(context);
    final radius = BorderRadius.circular(20);
    return RowFocusOutline(
      radius: radius,
      child: Material(
        color: selected ? p.accentSoft : p.surface,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          selected: selected,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 4,
          ),
          leading: MediaQuery.textScalerOf(context).scale(17) > 22
              ? null
              : Icon(icon, color: selected ? p.accentDeep : p.body, size: 23),
          title: Text(title, style: Theme.of(context).textTheme.titleMedium),
          trailing: MotionSwap(
            value: selected,
            child: Icon(
              selected ? Icons.check_rounded : Icons.chevron_right_rounded,
              color: selected ? p.accentDeep : p.muted,
              size: 21,
            ),
          ),
          onTap: () {
            if (pane != null) {
              pane.open(page);
            } else {
              FocusScope.of(context).unfocus();
              Navigator.of(context).push<void>(fadeSlideRoute(context, page));
            }
          },
        ),
      ),
    );
  }
}
