import 'package:material_ui/material_ui.dart';

import '../../../widgets/app_switch.dart';
import '../../../widgets/motion.dart';
import '../../../widgets/reserved_space.dart';
import '../../../widgets/preference_layout.dart';

/// Keep the same line breaks while a local preference is being read.
class PreferenceSwitch extends StatelessWidget {
  const PreferenceSwitch({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    required this.loadingLabel,
    this.subtitle,
  });

  final Widget title;
  final Widget? subtitle;
  final bool? value;
  final ValueChanged<bool>? onChanged;
  final String loadingLabel;

  @override
  Widget build(BuildContext context) {
    final selected = value;
    if (selected == null) {
      return ListTile(
        title: title,
        subtitle: PreferenceLayout.caption(subtitle),
        trailing: ReservedSpace(
          sample: const AppSwitch(value: false, onChanged: null, inTile: true),
          child: BusyDots(label: loadingLabel),
        ),
      );
    }
    return AppSwitchTile(
      title: title,
      subtitle: subtitle,
      value: selected,
      onChanged: onChanged,
    );
  }
}
