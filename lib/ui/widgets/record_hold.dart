import 'package:flutter/gestures.dart' show LongPressGestureRecognizer;
import 'package:material_ui/material_ui.dart';

import '../../core/recording_gesture.dart';

/// Hold is a pointer shortcut. Assistive technology uses the explicit buttons.
/// Keep this recognizer above the animated control while its face changes.
class RecordHold extends StatefulWidget {
  const RecordHold({
    required this.start,
    required this.stop,
    required this.cancel,
    required this.child,
    this.slide,
    super.key,
  });

  final VoidCallback? start;
  final VoidCallback stop;
  final VoidCallback cancel;
  final Widget child;
  final ({GlobalKey? startArea, ValueChanged<Offset> onMove})? slide;

  @override
  State<RecordHold> createState() => _RecordHoldState();
}

class _RecordHoldState extends State<RecordHold> {
  bool _held = false;
  int? _pointer;

  void _start(LongPressStartDetails details) {
    final start = widget.start;
    if (start == null || _held) return;
    final area = widget.slide?.startArea;
    if (area != null) {
      final box = area.currentContext?.findRenderObject() as RenderBox?;
      if (box == null ||
          !box.size.contains(box.globalToLocal(details.globalPosition))) {
        return;
      }
    }
    _held = true;
    start();
  }

  void _end(bool cancel) {
    if (!_held) return;
    _held = false;
    (cancel ? widget.cancel : widget.stop)();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (event) => _pointer ??= event.pointer,
    onPointerUp: (event) {
      if (_pointer == event.pointer) _pointer = null;
    },
    onPointerCancel: (event) {
      if (_pointer != event.pointer) return;
      _pointer = null;
      _end(true);
    },
    child: RawGestureDetector(
      excludeFromSemantics: true,
      gestures: {
        if (widget.start != null || _held)
          LongPressGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                () => LongPressGestureRecognizer(
                  duration: widget.slide == null ? null : recordingHoldDelay,
                ),
                (recognizer) {
                  recognizer.onLongPressStart = _start;
                  recognizer.onLongPressMoveUpdate = (details) {
                    if (_held) {
                      widget.slide?.onMove(details.globalPosition);
                    }
                  };
                  recognizer.onLongPressEnd = (_) => _end(false);
                  recognizer.onLongPressCancel = () => _end(true);
                },
              ),
      },
      child: widget.child,
    ),
  );
}
