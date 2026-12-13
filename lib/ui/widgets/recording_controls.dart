import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_palette.dart';
import 'motion_transition.dart';
import 'buttons.dart';
import 'glass.dart';

/// The keyboard keeps discard within reach. In the recorder it lives in the
/// header, away from the button that sends the completed recording.
class RecordControls extends StatelessWidget {
  const RecordControls({
    super.key,
    required this.paused,
    required this.strings,
    required this.actions,
    this.compact = false,
    this.finished = false,
  });

  final bool paused;
  final AppStrings strings;
  final RecordingActions actions;
  final bool compact;
  final bool finished;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final pauseLabel = paused ? strings.recResume : strings.recPause;
    final pauseIcon = paused ? Icons.play_arrow_rounded : Icons.pause_rounded;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: compact ? 380 : 460),
      child: GlassSurface(
        padding: const EdgeInsets.all(6),
        child: Row(
          children: [
            if (compact)
              IconButton(
                tooltip: strings.recCancel,
                onPressed: actions.cancel,
                color: palette.coralInk,
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            if (!compact)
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
                            minimumSize: const Size.square(56),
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
            Expanded(child: _stopButton(context)),
            if (compact) ...[
              const SizedBox(width: 6),
              IconButton(
                tooltip: pauseLabel,
                onPressed: actions.togglePause,
                icon: MotionSwap(
                  value: paused,
                  child: Icon(pauseIcon, size: 26),
                ),
              ),
            ],
          ],
        ),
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
        return IconButton.filled(
          tooltip: label,
          onPressed: actions.stop,
          icon: const Icon(Icons.stop_rounded),
        );
      }
      return PillButton(
        icon: large || finished ? null : Icons.stop_rounded,
        label: label,
        height: compact ? 48 : 58,
        onTap: actions.stop,
      );
    },
  );
}

/// A null callback disables the corresponding recording action.
class RecordingActions {
  const RecordingActions({this.cancel, this.stop, this.togglePause});

  final VoidCallback? cancel;
  final VoidCallback? stop;
  final VoidCallback? togglePause;
}
