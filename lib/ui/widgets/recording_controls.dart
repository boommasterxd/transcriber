import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/platform.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import 'motion_transition.dart';
import 'buttons.dart';
import 'glass.dart';
import 'motion_icons.dart';
import 'recording_slide.dart';

enum RecordControlMode { normal, holding, review, preparing }

/// The keyboard keeps discard within reach. In the recorder it lives in the
/// header, away from the button that sends the completed recording.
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
                  value: (mode, mode == RecordControlMode.normal && paused),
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
    final palette = context.palette;
    final pauseLabel = paused ? strings.recResume : strings.recPause;
    return Row(
      children: [
        if (compact)
          IconButton(
            tooltip: strings.recCancel,
            onPressed: actions.cancel,
            color: palette.coralInk,
            icon: const Icon(AppIcons.trash2),
          ),
        if (!compact && paused && !finished)
          Expanded(
            flex: 5,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: TextButton.icon(
                key: actions.resumeKey,
                style: TextButton.styleFrom(
                  minimumSize: Size(
                    AppTheme.controlExtent,
                    AppTheme.actionHeight,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  backgroundColor: palette.accentSoft,
                  foregroundColor: palette.accentDeep,
                ),
                onPressed: actions.togglePause,
                icon: Icon(AppIcons.play, size: isDesktop ? 18 : 23),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(pauseLabel),
                ),
              ),
            ),
          )
        else if (!compact)
          MotionReveal(
            axis: Axis.horizontal,
            child: finished
                ? null
                : Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: IconButton(
                      tooltip: pauseLabel,
                      onPressed: actions.togglePause,
                      style: IconButton.styleFrom(
                        minimumSize: Size.square(AppTheme.actionHeight),
                      ),
                      icon: Icon(AppIcons.pause, size: isDesktop ? 20 : 29),
                    ),
                  ),
          )
        else
          const SizedBox(width: 6),
        Expanded(flex: 6, child: _stopButton(context)),
        if (compact) ...[
          const SizedBox(width: 6),
          PlaybackSymbol(
            play: paused,
            size: 26,
            button: (icon) => IconButton(
              key: actions.resumeKey,
              tooltip: pauseLabel,
              onPressed: actions.togglePause,
              icon: icon,
            ),
          ),
        ],
      ],
    );
  }

  Widget _stopButton(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final label = compact ? strings.recStopShort : strings.transcribeAction;
      final large =
          bounds.maxWidth <
          MediaQuery.textScalerOf(context).scale(16) * (compact ? 8 : 10.5);
      if (large && compact) {
        return IconButton.filled(
          tooltip: label,
          onPressed: actions.stop,
          icon: const Icon(AppIcons.square),
        );
      }
      return PillButton(
        icon: large || finished || (paused && !compact)
            ? null
            : AppIcons.square,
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
