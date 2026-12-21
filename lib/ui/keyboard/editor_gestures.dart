import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// Android reuses the same view across editors. End the complete gesture,
/// including pending taps, without remounting the IME or its platform channel.
class EditorGestures extends StatefulWidget {
  const EditorGestures({required this.changes, required this.child, super.key});

  final Listenable changes;
  final Widget child;

  @override
  State<EditorGestures> createState() => _EditorGesturesState();
}

class _EditorGesturesState extends State<EditorGestures>
    with WidgetsBindingObserver {
  final _pointers = <int>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.changes.addListener(_cancel);
  }

  @override
  void didUpdateWidget(EditorGestures oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.changes == oldWidget.changes) return;
    oldWidget.changes.removeListener(_cancel);
    _cancel();
    widget.changes.addListener(_cancel);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _cancel();
  }

  void _cancel() {
    for (final pointer in _pointers) {
      GestureBinding.instance.cancelPointer(pointer);
    }
    _pointers.clear();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.changes.removeListener(_cancel);
    _cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (event) => _pointers.add(event.pointer),
    onPointerCancel: (event) => _pointers.remove(event.pointer),
    onPointerUp: (event) => _pointers.remove(event.pointer),
    child: widget.child,
  );
}
