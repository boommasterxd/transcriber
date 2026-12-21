import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/fade_edges.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../desktop/window_frame.dart';
import '../../../widgets/app_scaffold.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/hover_group.dart';
import '../../../widgets/navigation_title.dart';
import '../../../widgets/preference_layout.dart';
import '../../../widgets/tab_slide.dart';

/// Settings can be pushed on a phone or occupy the secondary tablet pane.
class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.title,
    required this.children,
    this.footer,
    this.list,
    this.isMenu = false,
  }) : listTab = null;

  const SettingsPage.tabs({
    super.key,
    required this.title,
    required this.children,
    required int this.listTab,
    required Widget this.list,
  }) : isMenu = false,
       footer = null;

  final String title;
  final List<Widget> children;
  final Widget? footer;
  final Widget? list;
  final int? listTab;
  final bool isMenu;

  @override
  Widget build(BuildContext context) {
    final pane = SettingsPane.maybeOf(context);
    final split = pane?.split ?? false;
    final embedded = !isMenu && split;
    final inset = PreferenceLayout.pageInset;
    final column = isMenu
        ? AppTheme.readingWidth
        : PreferenceLayout.contentWidth;
    final page = SafeArea(
      child: LayoutBuilder(
        builder: (context, bounds) {
          // Limit the rows, keeping the scrollbar and hit area at the pane edge.
          final margin = math.max(0.0, (bounds.maxWidth - column) / 2);
          final edge = margin + inset;
          return Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  margin +
                      (embedded
                          ? inset + AppTheme.cardInset
                          : WindowFrame.edge(context)),
                  WindowFrame.top(context, mobile: embedded ? 16 : 8),
                  margin +
                      (isDesktop && (!split || embedded)
                          ? WindowFrame.trailing(context)
                          : 18),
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
              Expanded(child: _scrollArea(edge)),
            ],
          );
        },
      ),
    );
    return pane == null ? AppScaffold(body: page) : page;
  }

  Widget _scrollArea(double edge) => FadeEdges.builder(
    builder: (context, controller) => HoverGroup(
      child: CustomScrollView(
        key: isMenu ? const PageStorageKey<String>('settings-menu') : null,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        controller: controller,
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              edge,
              isDesktop ? 12 : 10,
              edge,
              footer == null && list == null ? 32 : 0,
            ),
            sliver: SliverList.list(children: children),
          ),
          if (list != null) _listBody(context, edge),
          if (footer != null)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(edge, 28, edge, 18),
                child: Align(alignment: Alignment.bottomCenter, child: footer),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _listBody(BuildContext context, double edge) {
    final body = SliverPadding(
      padding: EdgeInsets.fromLTRB(edge, 0, edge, 32),
      sliver: list,
    );
    return listTab == null
        ? body
        : SliverClipRect(
            clipper: _TabClip(MediaQuery.heightOf(context)),
            sliver: TabSlide.sliver(index: listTab, child: body),
          );
  }
}

/// Clip sideways tab transitions, letting the scroll view clip rows that
/// are still moving up from below the list's new bottom edge.
class _TabClip extends CustomClipper<Rect> {
  const _TabClip(this.height);
  final double height;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width, height);

  @override
  bool shouldReclip(_TabClip oldClipper) => height != oldClipper.height;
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
