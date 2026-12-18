import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../desktop/window_frame.dart';
import '../../../widgets/app_dialog.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/reserved_space.dart';

class RecordHeader extends StatelessWidget {
  const RecordHeader({
    super.key,
    required this.strings,
    required this.onCancel,
    required this.captured,
    this.holding = false,
  });

  final AppStrings strings;
  final VoidCallback? onCancel;
  final bool captured;
  final bool holding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      isDesktop ? WindowFrame.edge(context) : 22,
      WindowFrame.top(context),
      isDesktop ? WindowFrame.trailing(context) : 14,
      6,
    ),
    child: Row(
      children: [
        Expanded(
          child: WindowCaption(
            child: Text(
              strings.recTitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
        ),
        AnimatedOpacity(
          curve: AppMotion.fade,
          opacity: holding ? 0 : 1,
          duration: AppTheme.motion(context),
          child: ExcludeSemantics(
            excluding: holding,
            child:
                MediaQuery.textScalerOf(context).scale(16) > 20 ||
                    (isDesktop && MediaQuery.widthOf(context) < 560)
                ? IconButton(
                    tooltip: captured ? strings.recCancel : strings.cancel,
                    onPressed: onCancel,
                    color: context.palette.coralInk,
                    icon: MotionSwap(
                      value: captured,
                      child: Icon(captured ? AppIcons.trash2 : AppIcons.x),
                    ),
                  )
                : TextButton.icon(
                    onPressed: onCancel,
                    icon: MotionSwap(
                      value: captured,
                      child: Icon(
                        captured ? AppIcons.trash2 : AppIcons.x,
                        size: 19,
                      ),
                    ),
                    label: ReservedSpace(
                      sample: Text(
                        captured ? strings.cancel : strings.recCancel,
                      ),
                      alignment: Alignment.centerRight,
                      child: MotionSwap(
                        value: captured,
                        child: Text(
                          captured ? strings.recCancel : strings.cancel,
                        ),
                      ),
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: captured
                          ? context.palette.coralInk
                          : context.palette.ink,
                    ),
                  ),
          ),
        ),
      ],
    ),
  );
}

Future<bool> confirmDiscardRecording(
  BuildContext context,
  AppStrings strings,
) => showDecision(
  context,
  AppDialog(
    title: strings.discardRecording,
    symbol: const Icon(AppIcons.micOff),
    labels: (cancel: strings.cancel, confirm: strings.recCancel),
    destructive: true,
  ),
);
