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
    child: Row(
      children: [
        if (actions.back case final back?)
          _group([
            _action(
              actions.delete == null
                  ? Icons.close_rounded
                  : Icons.arrow_back_ios_new_rounded,
              actions.delete == null ? strings.cancel : strings.actionBack,
              back,
            ),
          ]),
        if (actions.back != null) const SizedBox(width: 12),
        Expanded(
          child: MotionSize(
            alignment: Alignment.centerLeft,
            child: MotionSwap(
              alignment: Alignment.centerLeft,
              value: title,
              child: NavigationTitle(title),
            ),
          ),
        ),
        const SizedBox(width: 10),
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
      ],
    ),
  );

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
