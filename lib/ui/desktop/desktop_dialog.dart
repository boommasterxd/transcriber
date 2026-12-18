import 'package:material_ui/material_ui.dart';

import '../widgets/app_dialog.dart';
import '../widgets/dialog_heading.dart';

/// Keep the entire prompt reachable even in a short, magnified window.
class DesktopDialog extends StatelessWidget {
  const DesktopDialog({
    required this.title,
    required this.content,
    required this.actions,
    super.key,
  });

  final String title;
  final Widget content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => DialogFrame(
    maxWidth: 480,
    children: [
      DialogHeading(
        Semantics(
          header: true,
          namesRoute: true,
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
      ),
      const SizedBox(height: 16),
      content,
      const SizedBox(height: 20),
      Wrap(
        alignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: actions,
      ),
    ],
  );
}
