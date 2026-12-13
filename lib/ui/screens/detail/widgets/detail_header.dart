import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../widgets/glass.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/navigation_title.dart';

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
    VoidCallback share,
    VoidCallback copy,
    VoidCallback? delete,
  })
  actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 8, 18, 6),
    child: LayoutBuilder(
      builder: (context, bounds) {
        final back = actions.back;
        final buttonsWidth =
            2 * kMinInteractiveDimension +
            11 +
            (back == null ? 0 : kMinInteractiveDimension + 12) +
            (actions.delete == null ? 0 : kMinInteractiveDimension + 9);
        final inline =
            bounds.maxWidth - buttonsWidth >=
            MediaQuery.textScalerOf(context).scale(112);
        final heading = MotionSize(
          alignment: AlignmentDirectional.centerStart,
          child: MotionSwap(
            alignment: AlignmentDirectional.centerStart,
            value: title,
            child: NavigationTitle(title),
          ),
        );
        final toolbar = Row(
          children: [
            if (back != null) ...[_back(back), const SizedBox(width: 12)],
            if (inline) Expanded(child: heading) else const Spacer(),
            const SizedBox(width: 10),
            ..._noteActions(context),
          ],
        );
        if (inline) return toolbar;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [toolbar, const SizedBox(height: 8), heading],
        );
      },
    ),
  );

  Widget _back(VoidCallback back) => _group([
    _action(
      actions.delete == null
          ? Icons.close_rounded
          : Icons.arrow_back_ios_new_rounded,
      actions.delete == null ? strings.actionClose : strings.actionBack,
      back,
    ),
  ]);

  List<Widget> _noteActions(BuildContext context) => [
    _group([
      Semantics(
        liveRegion: true,
        child: _action(
          copied ? Icons.check_rounded : Icons.copy_rounded,
          copied ? strings.shCopied : strings.copyTranscript,
          actions.copy,
          color: copied ? context.palette.mintInk : null,
        ),
      ),
      SizedBox(
        height: 20,
        child: VerticalDivider(width: 1, color: context.palette.line),
      ),
      _action(Icons.ios_share_rounded, strings.actionShare, actions.share),
    ]),
    MotionReveal(
      axis: Axis.horizontal,
      alignment: Alignment.centerRight,
      child: actions.delete == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(left: 9),
              child: _group([
                _action(
                  Icons.delete_outline_rounded,
                  strings.actionDelete,
                  actions.delete!,
                ),
              ]),
            ),
    ),
  ];

  Widget _group(List<Widget> children) => GlassSurface(
    child: Material(
      type: MaterialType.transparency,
      child: Row(mainAxisSize: MainAxisSize.min, children: children),
    ),
  );

  Widget _action(
    IconData icon,
    String label,
    VoidCallback onTap, {
    Color? color,
  }) => SizedBox.square(
    dimension: kMinInteractiveDimension,
    child: IconButton(
      tooltip: label,
      onPressed: onTap,
      iconSize: 22,
      color: color,
      icon: MotionSwap(value: icon, child: Icon(icon)),
    ),
  );
}
