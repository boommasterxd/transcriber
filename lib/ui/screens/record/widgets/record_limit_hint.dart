import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/utils/formatting.dart';
import '../../../../state/recording_controller.dart';
import '../../../widgets/motion_transition.dart';

/// Shows the model-specific cap and keeps completed audio under user control.
class RecordLimitHint extends ConsumerWidget {
  const RecordLimitHint({
    super.key,
    required this.strings,
    required this.closing,
  });

  final AppStrings strings;
  final RecordingState? closing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = closing;
    final display = snapshot == null
        ? ref.watch(recordingControllerProvider.select(_display))
        : _display(snapshot);
    if (display == null) return const SizedBox.shrink();
    final (phase, seconds) = display;
    final text = switch (phase) {
      _LimitPhase.failed => strings.recFailure,
      _LimitPhase.reached => strings.recLimitReached,
      _LimitPhase.warning => strings.recLimitWarning(formatDuration(seconds)),
      _LimitPhase.normal => strings.recLimit(formatDuration(seconds)),
    };
    return _LimitStatus(phase: phase, text: text);
  }

  static (_LimitPhase, int)? _display(RecordingState state) {
    final boundary = state.boundary;
    final maximum = boundary.maxDurationSec;
    if (maximum == 0) return null;
    if (boundary.failed) return (_LimitPhase.failed, 0);
    if (boundary.reached) return (_LimitPhase.reached, 0);
    final remaining = (maximum - state.elapsedSec).clamp(0, maximum);
    return remaining <= 60
        ? (_LimitPhase.warning, remaining)
        : (_LimitPhase.normal, maximum);
  }
}

enum _LimitPhase { normal, warning, reached, failed }

class _LimitStatus extends StatefulWidget {
  const _LimitStatus({required this.phase, required this.text});

  final _LimitPhase phase;
  final String text;

  @override
  State<_LimitStatus> createState() => _LimitStatusState();
}

class _LimitStatusState extends State<_LimitStatus> {
  late bool _announce = widget.phase != _LimitPhase.normal;

  @override
  void didUpdateWidget(_LimitStatus oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The countdown stays readable without interrupting TalkBack every second.
    _announce =
        widget.phase != _LimitPhase.normal && widget.phase != oldWidget.phase;
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      container: true,
      liveRegion: _announce,
      child: MotionSize(
        alignment: Alignment.center,
        child: MotionSwap(
          value: widget.phase,
          child: Text(
            widget.text,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: widget.phase == _LimitPhase.normal
                  ? palette.muted
                  : palette.coralInk,
            ),
          ),
        ),
      ),
    );
  }
}
