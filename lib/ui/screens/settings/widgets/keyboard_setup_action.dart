import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_palette.dart';

/// Each Android prerequisite is both a status row and its next available action.
class KeyboardSetupAction extends StatelessWidget {
  const KeyboardSetupAction({
    super.key,
    required this.label,
    required this.done,
    required this.onTap,
    this.external = true,
  });

  final String label;
  final bool done;
  final VoidCallback? onTap;
  final bool external;

  @override
  Widget build(BuildContext context) => Semantics(
    checked: done,
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      enabled: done || onTap != null,
      onTap: onTap,
      title: Text(label),
      leading: Icon(
        done ? Icons.check_circle_rounded : Icons.circle_outlined,
        color: done ? context.palette.mintInk : context.palette.muted,
      ),
      trailing: onTap == null
          ? null
          : Icon(
              external ? Icons.open_in_new_rounded : Icons.mic_none_rounded,
              color: context.palette.accentDeep,
            ),
    ),
  );
}
