import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import 'motion_transition.dart';
import 'buttons.dart';
import 'glass.dart';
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
        padding: const EdgeInsets.all(6),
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
                      icon: Icons.mic_rounded,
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
    final pauseIcon = paused ? Icons.play_arrow_rounded : Icons.pause_rounded;
    return Row(
      children: [
        if (compact)
          IconButton(
            tooltip: strings.recCancel,
            onPressed: actions.cancel,
            color: palette.coralInk,
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        if (!compact && paused && !finished)
          Expanded(
            flex: 5,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: TextButton.icon(
                key: actions.resumeKey,
                style: TextButton.styleFrom(
                  minimumSize: const Size(
                    kMinInteractiveDimension,
                    AppTheme.actionHeight,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  backgroundColor: palette.accentSoft,
                  foregroundColor: palette.accentDeep,
                ),
                onPressed: actions.togglePause,
                icon: const Icon(Icons.play_arrow_rounded, size: 23),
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
                        minimumSize: const Size.square(AppTheme.actionHeight),
                      ),
                      icon: MotionSwap(
                        value: paused,
                        child: Icon(pauseIcon, size: 29),
                      ),
                    ),
                  ),
          )
        else
          const SizedBox(width: 6),
        Expanded(flex: 6, child: _stopButton(context)),
        if (compact) ...[
          const SizedBox(width: 6),
          IconButton(
            key: actions.resumeKey,
            tooltip: pauseLabel,
            onPressed: actions.togglePause,
            icon: MotionSwap(value: paused, child: Icon(pauseIcon, size: 26)),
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
          icon: const Icon(Icons.stop_rounded),
        );
      }
      return PillButton(
        icon: large || finished || (paused && !compact)
            ? null
            : Icons.stop_rounded,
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
