import 'package:material_ui/material_ui.dart';

import '../../../../core/fade_edges.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../desktop/window_frame.dart';
import '../../../widgets/app_scaffold.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/navigation_title.dart';
import '../../../widgets/preference_layout.dart';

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
    final pane = SettingsPane.maybeOf(context);
    final split = pane?.split ?? false;
    final embedded = !isMenu && split;
    final inset = isDesktop ? AppTheme.desktopInset : 10.0;
    final column = isMenu
        ? AppTheme.readingWidth
        : PreferenceLayout.contentWidth;
    final page = SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: column),
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  embedded
                      ? inset + PreferenceLayout.inset
                      : WindowFrame.edge(context),
                  WindowFrame.top(context, mobile: embedded ? 16 : 8),
                  isDesktop && (!split || embedded)
                      ? WindowFrame.trailing(context)
                      : 18,
                  5,
                ),
                child: Row(
                  children: [
                    if (!embedded) ...[
                      IconCircleButton(
                        icon: AppIcons.chevronLeft,
                        onTap: () => Navigator.of(context).maybePop(),
                      ),
                      SizedBox(width: isDesktop ? 10 : 14),
                    ],
                    Expanded(
                      child: WindowCaption(child: NavigationTitle(title)),
                    ),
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
                          inset,
                          isDesktop ? 12 : 10,
                          inset,
                          footer == null && list == null ? 32 : 0,
                        ),
                        sliver: SliverList.list(children: children),
                      ),
                      if (list != null)
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(inset, 0, inset, 32),
                          sliver: list,
                        ),
                      if (footer != null)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(inset, 28, inset, 18),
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
    return pane == null ? AppScaffold(body: page) : page;
  }
}

/// Let links in the active pane use the same presentation as the sidebar.
class SettingsPane extends InheritedWidget {
  const SettingsPane({
    super.key,
    required this.split,
    required this.open,
    required super.child,
  });
  final bool split;
  final ValueChanged<Widget> open;

  static SettingsPane? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SettingsPane>();

  @override
  bool updateShouldNotify(SettingsPane oldWidget) =>
      split != oldWidget.split || open != oldWidget.open;
}
