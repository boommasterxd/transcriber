import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/hover_icon.dart';
import '../../../desktop/window_frame.dart';
import '../../../widgets/app_dialog.dart';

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
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
        ),
        if (!captured && !holding)
          IconButton(
            tooltip: strings.cancel,
            onPressed: onCancel,
            icon: const MotionIcon.action(AppIcons.x),
          )
        else
          SizedBox(height: AppTheme.controlExtent),
      ],
    ),
  );
}

Future<bool> confirmDiscardRecording(
  BuildContext context,
  AppStrings strings, {
  required bool live,
}) => showDecision(
  context,
  AppDialog(
    title: strings.discardRecording,
    content: live ? Text(strings.discardLiveAudio) : null,
    symbol: const MotionIcon(AppIcons.micOff),
    labels: (cancel: strings.cancel, confirm: strings.recCancel),
    destructive: true,
  ),
);
