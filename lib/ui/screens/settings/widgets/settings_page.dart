import 'package:material_ui/material_ui.dart';

import '../../../../core/fade_edges.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../widgets/app_scaffold.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/navigation_title.dart';

/// Settings can be pushed on a phone or occupy the secondary tablet pane.
class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.title,
    required this.children,
    this.footer,
    this.list,
    this.isMenu = false,
  });

  final String title;
  final List<Widget> children;
  final Widget? footer;
  final Widget? list;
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
              Padding(
                padding: EdgeInsets.fromLTRB(
                  embedded ? 22 : 18,
                  embedded ? 16 : 8,
                  18,
                  5,
                ),
                child: Row(
                  children: [
                    if (!embedded) ...[
                      IconCircleButton(
                        icon: Icons.arrow_back_ios_new_rounded,
                        onTap: () => Navigator.of(context).maybePop(),
                      ),
                      const SizedBox(width: 14),
                    ],
                    Expanded(child: NavigationTitle(title)),
                  ],
                ),
              ),
              Expanded(
                child: FadeEdges.builder(
                  builder: (context, controller) => CustomScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    controller: controller,
                    slivers: [
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          20,
                          14,
                          20,
                          footer == null && list == null ? 32 : 0,
                        ),
                        sliver: SliverList.list(children: children),
                      ),
                      if (list != null)
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                          sliver: list,
                        ),
                      if (footer != null)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 28, 20, 18),
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: footer,
                            ),
                          ),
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
