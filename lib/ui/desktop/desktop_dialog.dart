import 'package:material_ui/material_ui.dart';

import '../../core/theme/hover_icon.dart';
import '../widgets/app_dialog.dart';
import '../widgets/dialog_heading.dart';
import '../widgets/motion_transition.dart';

/// Keep the entire prompt reachable even in a short, magnified window.
class DesktopDialog extends StatelessWidget {
  const DesktopDialog({
    required this.title,
    required this.icon,
    required this.content,
    required this.actions,
    this.pendingLabels,
    super.key,
  });

  final String title;
  final IconData icon;
  final Widget content;
  final List<DialogChoice> actions;
  final List<String>? pendingLabels;

  @override
  Widget build(BuildContext context) => DialogFrame(
    maxWidth: 480,
    children: [
      MotionSize(
        child: DialogHeading(
          Text(title),
          symbol: MotionSwap(value: icon, child: MotionIcon(icon)),
        ),
      ),
      const SizedBox(height: 16),
      content,
      const SizedBox(height: 20),
      MotionSwap.resizing(
        value: actions.length,
        crossFade: true,
        child: DecisionActions(actions: actions, pendingLabels: pendingLabels),
      ),
    ],
  );
}
