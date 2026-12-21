import 'dart:async';

import 'package:flutter/gestures.dart';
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
  Timer? _repeatWindow;
  Offset? _release;

  @override
  void dispose() {
    _repeatWindow?.cancel();
    super.dispose();
  }

  void _down(PointerDownEvent event) {
    // Stop can become a microphone before a double tap has finished.
    final previous = _release;
    if (!widget.state.isActive &&
        previous != null &&
        (event.position - previous).distance <= kDoubleTapSlop) {
      GestureBinding.instance.cancelPointer(event.pointer);
      return;
    }
    if (_slide == null) {
      _right = event.localPosition.dx < context.size!.width / 2;
    }
  }

  void _up(PointerUpEvent event) {
    if (!widget.state.isActive || _slide != null) return;
    _release = event.position;
    _repeatWindow?.cancel();
    _repeatWindow = Timer(kDoubleTapTimeout, () => _release = null);
  }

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
    if (!mounted || _slide == null) return;
    setState(() => _slide = null);
    action?.call();
  }

  @override
  Widget build(BuildContext context) {
    final phase = widget.state.phase;
    final paused = phase == DictationPhase.paused;
    return Listener(
      onPointerDown: _down,
      onPointerUp: _up,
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
