import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../widgets/app_scaffold.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/surfaces.dart';

/// Settings can be pushed on a phone or occupy the secondary tablet pane.
class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.title,
    required this.children,
    this.footer,
    this.isMenu = false,
  });

  final String title;
  final List<Widget> children;
  final Widget? footer;
  final bool isMenu;

  @override
  Widget build(BuildContext context) {
    final split = SettingsPane.maybeOf(context) != null;
    final embedded = !isMenu && split;
    final page = SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppTheme.readingWidth),
          child: Column(
            children: [
              if (!embedded)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
                    child: IconCircleButton(
                      icon: Icons.arrow_back_ios_new_rounded,
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                ),
              Expanded(
                child: FadeEdges(
                  builder: (context, controller) => ListView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    controller: controller,
                    padding: EdgeInsets.fromLTRB(
                      20,
                      embedded ? 26 : 10,
                      20,
                      32,
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(2, 0, 2, 18),
                        child: ScreenTitle(title),
                      ),
                      ...children,
                      if (footer != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 28),
                          child: footer,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return split ? page : AppScaffold(body: page);
  }
}

/// Let links in the active pane use the same presentation as the sidebar.
class SettingsPane extends InheritedWidget {
  const SettingsPane({super.key, required this.open, required super.child});
  final ValueChanged<Widget> open;

  static SettingsPane? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SettingsPane>();

  @override
  bool updateShouldNotify(SettingsPane oldWidget) => open != oldWidget.open;
}
