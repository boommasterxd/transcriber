import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/hover_icon.dart';
import 'hover_group.dart';
import 'motion_transition.dart';
import 'buttons.dart';
import 'glass.dart';
import 'motion_icons.dart';
import 'recording_slide.dart';

enum RecordControlMode { normal, holding, review, preparing }

/// Shared action order for the recorder and dictation keyboard.
class RecordControls extends StatelessWidget {
  const RecordControls({
    super.key,
    required this.paused,
    required this.strings,
    required this.actions,
    this.compact = false,
    this.mode = RecordControlMode.normal,
  });

  final bool paused;
  final AppStrings strings;
  final RecordingActions actions;
  final bool compact;
  final RecordControlMode mode;

  bool get finished => mode == RecordControlMode.review;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: compact ? 380 : AppTheme.dockWidth),
      child: GlassSurface(
        floating: !compact,
        padding: EdgeInsets.all(AppTheme.dockPadding),
        child: compact
            ? _buttons(context)
            : MotionSize(
                alignment: Alignment.bottomCenter,
                child: MotionSwap(
                  value: mode,
                  child: switch (mode) {
                    RecordControlMode.holding => HoldRecordingRow(
                      transcribe: true,
                      strings: strings,
                      slide: actions.slide!,
                    ),
                    RecordControlMode.preparing => PillButton(
                      label: strings.tabRecord,
                      icon: AppIcons.mic,
                      onTap: null,
                    ),
                    _ => _buttons(context),
                  },
                ),
              ),
      ),
    );
  }

  Widget _buttons(BuildContext context) {
    final pauseLabel = paused ? strings.recResume : strings.recPause;
    return HoverGroup(
      child: Row(
        children: [
          HoverTarget.pill(
            child: IconButton(
              tooltip: strings.recCancel,
              onPressed: actions.cancel,
              icon: const MotionIcon.action(AppIcons.trash2),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(child: _stopButton(context)),
          if (!finished) ...[
            const SizedBox(width: 6),
            PlaybackSymbol(
              play: paused,
              size: AppTheme.toolbarIconSize,
              button: (icon) => HoverTarget.pill(
                child: IconButton(
                  key: compact || paused ? actions.resumeKey : null,
                  tooltip: pauseLabel,
                  onPressed: actions.togglePause,
                  icon: icon,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _stopButton(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final label = compact ? strings.recStopShort : strings.transcribeAction;
      final large =
          bounds.maxWidth <
          MediaQuery.textScalerOf(context).scale(16) * (compact ? 8 : 10.5);
      if (large && compact) {
        return HoverTarget.pill(
          child: IconButton.filled(
            tooltip: label,
            onPressed: actions.stop,
            icon: const MotionIcon(AppIcons.square),
          ),
        );
      }
      return PillButton(
        icon: large || finished ? null : AppIcons.square,
        label: label,
        compact: compact,
        onTap: actions.stop,
      );
    },
  );
}

/// A null callback disables the corresponding recording action.
class RecordingActions {
  const RecordingActions({
    this.cancel,
    this.stop,
    this.togglePause,
    this.slide,
    this.resumeKey,
  });

  final VoidCallback? cancel;
  final VoidCallback? stop;
  final VoidCallback? togglePause;
  final RecordingSlide? slide;
  final GlobalKey? resumeKey;
}
