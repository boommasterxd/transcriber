import 'package:material_ui/material_ui.dart';

import '../../../widgets/motion_transition.dart';
import '../../../widgets/preference_layout.dart';

/// Pass only visible rows. An optional header stays in place while its
/// dependent rows appear and disappear, including their first divider.
class SettingsRows extends StatelessWidget {
  const SettingsRows({super.key, required this.children, this.header});

  final List<Widget> children;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final top = header;
    final rows = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, row) in children.indexed) ...[
          if (index > 0 || top != null) const SettingsDivider(),
          row,
        ],
      ],
    );
    return PreferenceLayout(
      child: top == null
          ? rows
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                top,
                MotionReveal(child: children.isEmpty ? null : rows),
              ],
            ),
    );
  }
}

class SettingsDivider extends StatelessWidget {
  const SettingsDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final inset = PreferenceLayout.inset;
    return Divider(height: 1, indent: inset, endIndent: inset);
  }
}
