import 'package:material_ui/material_ui.dart';

import '../../state/dictation_state.dart';
import '../widgets/record_hold.dart';
import '../widgets/recording_controls.dart';
import '../widgets/recording_slide.dart';

/// Keeps the original pointer alive through connection, resume and layout
/// changes. Reaching Pause consumes the release for this gesture.
class DictationHold extends StatefulWidget {
  const DictationHold({
    required this.state,
    required this.start,
    required this.actions,
    required this.builder,
    super.key,
  });

  final DictationState state;
  final VoidCallback? start;
  final RecordingActions actions;
  final Widget Function(GlobalKey resume, RecordingSlide? slide) builder;

  @override
  State<DictationHold> createState() => _DictationHoldState();
}

class _DictationHoldState extends State<DictationHold> {
  GlobalKey _resume = GlobalKey();
  RecordingSlide? _slide;
  bool _right = false;

  @override
  void didUpdateWidget(DictationHold oldWidget) {
    super.didUpdateWidget(oldWidget);
    final state = widget.state;
    if (!state.isActive || state.phase == DictationPhase.stopping) {
      _slide = null;
    }
  }

  void _start() {
    final paused = widget.state.phase == DictationPhase.paused;
    final action = paused ? widget.actions.togglePause : widget.start;
    if (action == null) return;
    // A second pause can arrive while the old Resume button is fading out.
    if (paused) _resume = GlobalKey();
    setState(() => _slide = RecordingSlide(pauseOnRight: _right));
    action();
  }

  void _move(Offset point) {
    if (!widget.state.isLive) {
      return;
    }
    if (_slide?.reach(point) ?? false) {
      setState(() => _slide = null);
      widget.actions.togglePause!();
    }
  }

  void _end(VoidCallback? action) {
    if (_slide == null) return;
    setState(() => _slide = null);
    action?.call();
  }

  @override
  Widget build(BuildContext context) {
    final phase = widget.state.phase;
    final paused = phase == DictationPhase.paused;
    return Listener(
      onPointerDown: (event) {
        if (_slide == null) {
          _right = event.localPosition.dx < context.size!.width / 2;
        }
      },
      child: RecordHold(
        start: (phase == DictationPhase.ready && widget.start != null) || paused
            ? _start
            : null,
        stop: () => _end(widget.actions.stop),
        cancel: () => _end(widget.actions.cancel),
        slide: (startArea: paused ? _resume : null, onMove: _move),
        child: widget.builder(_resume, _slide),
      ),
    );
  }
}
