import 'package:material_ui/material_ui.dart';

import '../../../../core/platform.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/hover_icon.dart';
import '../../../route_motion.dart';
import '../../../widgets/preference_layout.dart';
import 'settings_page.dart';

/// A destination can replace the adjacent pane or open as its own route.
class SettingsNavigationTile extends StatelessWidget {
  const SettingsNavigationTile({
    super.key,
    required this.title,
    required this.icon,
    required this.page,
    this.selected = false,
    this.inRail = false,
  });

  final String title;
  final IconData icon;
  final Widget page;
  final bool selected;
  final bool inRail;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final pane = SettingsPane.maybeOf(context);
    return PreferenceDestination(
      title: title,
      selected: selected,
      showArrow: !inRail,
      leading: MediaQuery.textScalerOf(context).scale(17) > 22
          ? null
          : MotionIcon(
              icon,
              color: selected ? p.accentDeep : p.body,
              size: isDesktop ? 18 : 23,
            ),
      onTap: () {
        if (pane != null) {
          pane.open(page);
        } else {
          FocusScope.of(context).unfocus();
          Navigator.of(context).push<void>(fadeSlideRoute(context, page));
        }
      },
    );
  }
}
