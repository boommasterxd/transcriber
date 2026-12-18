import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/platform.dart';
import '../../../desktop/window_frame.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/navigation_title.dart';
import '../../../widgets/toolbar.dart';

class DetailHeader extends StatelessWidget {
  const DetailHeader({
    super.key,
    required this.strings,
    required this.title,
    required this.copied,
    required this.actions,
  });

  final String title;
  final AppStrings strings;
  final bool copied;
  final ({
    VoidCallback? back,
    VoidCallback? share,
    VoidCallback? save,
    VoidCallback? copy,
    VoidCallback? delete,
  })
  actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      WindowFrame.edge(context),
      WindowFrame.top(context),
      WindowFrame.edge(context),
      6,
    ),
    child: LayoutBuilder(
      builder: (context, bounds) {
        final back = actions.back;
        final size = AppTheme.controlExtent;
        final space = isDesktop
            ? WindowFrame.trailing(context) - WindowFrame.edge(context)
            : 0.0;
        final hasDelete = actions.delete != null || !isDesktop;
        final titleWidth =
            bounds.maxWidth -
            space -
            (back == null ? 0 : size + 12) -
            (hasDelete ? size + AppTheme.toolbarGap : 0) -
            (size * 3 + 12);
        final scaler = MediaQuery.textScalerOf(context);
        final lineHeight =
            scaler.scale(NavigationTitle.fontSize(titleWidth)) *
            NavigationTitle.lineHeight;
        final inline =
            titleWidth >= scaler.scale(112) &&
            (!isDesktop || lineHeight <= size);
        final fitsTwoLines = inline && lineHeight * 2 <= size;
        final heading = MotionSwap(
          value: title,
          alignment: AlignmentDirectional.centerStart,
          child: NavigationTitle(title, singleLine: !fitsTwoLines),
        );
        final toolbar = SizedBox(
          height: isDesktop ? size : null,
          child: Row(
            children: [
              if (back != null) _back(back),
              if (back != null && inline) const SizedBox(width: 12),
              Expanded(child: WindowCaption(child: inline ? heading : null)),
              if (inline) const SizedBox(width: 10),
              ..._noteActions(),
              if (isDesktop) SizedBox(width: space),
            ],
          ),
        );
        if (inline) return toolbar;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            toolbar,
            const SizedBox(height: 8),
            WindowCaption(child: heading),
          ],
        );
      },
    ),
  );

  Widget _back(VoidCallback back) => ToolbarGroup([
    ToolbarAction(
      actions.delete == null && actions.copy != null
          ? AppIcons.x
          : AppIcons.chevronLeft,
      actions.delete == null && actions.copy != null
          ? strings.actionClose
          : strings.actionBack,
      back,
    ),
  ]);

  List<Widget> _noteActions() => [
    ToolbarGroup([
      Semantics(
        liveRegion: true,
        child: ToolbarAction(
          AppIcons.copy,
          copied ? strings.shCopied : strings.copyTranscript,
          actions.copy,
          confirmed: copied,
        ),
      ),
      const ToolbarDivider(),
      ToolbarAction(AppIcons.download, strings.desktopSave, actions.save),
      const ToolbarDivider(),
      ToolbarAction(AppIcons.share, strings.actionShare, actions.share),
    ]),
    if (actions.delete != null)
      Padding(
        padding: EdgeInsetsDirectional.only(start: AppTheme.toolbarGap),
        child: ToolbarGroup([
          ToolbarAction(AppIcons.trash2, strings.actionDelete, actions.delete!),
        ]),
      ),
    if (actions.delete == null && !isDesktop)
      SizedBox(width: AppTheme.toolbarGap + AppTheme.controlExtent),
  ];
}
