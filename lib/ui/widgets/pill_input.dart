import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/hover_icon.dart';
import 'motion.dart';
import 'motion_transition.dart';

/// Resolve the same theme for plain fields and the dictionary's outer decorator.
InputDecoration pillInput(
  BuildContext context, {
  String? hint,
  Widget? leading,
  Widget? trailing,
}) => InputDecoration(
  hintText: hint,
  prefixIcon: leading,
  suffixIcon: trailing,
).applyDefaults(InputDecorationTheme.of(context));

Widget fieldIcon(IconData icon) =>
    MotionIcon(icon, size: AppTheme.fieldIconSize);

/// Disabled actions use the matching Lucide glyph without a hover painter.
IconButton fieldAction({
  required String tooltip,
  required IconData icon,
  required VoidCallback? onPressed,
}) => IconButton(
  tooltip: tooltip,
  onPressed: onPressed,
  icon: onPressed == null
      ? Icon(icon, size: AppTheme.fieldIconSize)
      : fieldIcon(icon),
);

IconButton fieldSubmit(
  BuildContext context, {
  required String tooltip,
  required String loadingLabel,
  required VoidCallback? onPressed,
}) => IconButton(
  tooltip: tooltip,
  onPressed: onPressed,
  color: context.palette.accentDeep,
  icon: MotionSwap(
    value: onPressed == null,
    child: onPressed == null
        ? BusyDots(label: loadingLabel, width: 23)
        : fieldIcon(AppIcons.check),
  ),
);
