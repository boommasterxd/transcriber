import 'package:material_ui/material_ui.dart';

import '../widgets/app_dialog.dart';
import '../widgets/dialog_heading.dart';

/// Keep the entire prompt reachable even in a short, magnified window.
class DesktopDialog extends StatelessWidget {
  const DesktopDialog({
    required this.title,
    required this.icon,
    required this.content,
    required this.actions,
    super.key,
  });

  final String title;
  final IconData icon;
  final Widget content;
  final List<DialogChoice> actions;

  @override
  Widget build(BuildContext context) => DialogFrame(
    maxWidth: 480,
    children: [
      DialogHeading.icon(title, icon: icon),
      const SizedBox(height: 16),
      content,
      const SizedBox(height: 20),
      DecisionActions(actions: actions),
    ],
  );
}
