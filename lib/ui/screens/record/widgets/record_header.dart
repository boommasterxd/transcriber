import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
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
    padding: const EdgeInsets.fromLTRB(22, 8, 14, 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            strings.recTitle,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        AnimatedOpacity(
          curve: AppMotion.fade,
          opacity: holding ? 0 : 1,
          duration: AppTheme.motion(context, 180),
          child: ExcludeSemantics(
            excluding: holding,
            child: MediaQuery.textScalerOf(context).scale(16) > 20
                ? IconButton(
                    tooltip: captured ? strings.recCancel : strings.cancel,
                    onPressed: onCancel,
                    color: context.palette.coralInk,
                    icon: MotionSwap(
                      value: captured,
                      child: Icon(
                        captured
                            ? Icons.delete_outline_rounded
                            : Icons.close_rounded,
                      ),
                    ),
                  )
                : TextButton.icon(
                    onPressed: onCancel,
                    icon: MotionSwap(
                      value: captured,
                      child: Icon(
                        captured
                            ? Icons.delete_outline_rounded
                            : Icons.close_rounded,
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
    symbol: const Icon(Icons.mic_off_outlined),
    labels: (cancel: strings.cancel, confirm: strings.recCancel),
    destructive: true,
  ),
);
