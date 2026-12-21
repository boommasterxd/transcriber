import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_dictation_focus.dart';
import '../../data/models/desktop_preferences.dart';
import '../../services/desktop/desktop_host.dart';
import '../../state/desktop_controller.dart';

/// Registered combinations may be consumed by the OS before Flutter sees a
/// key event. Route them to the active editor without changing global grants.
final class ShortcutCapture extends FocusNode {
  ShortcutCapture(this._accept) : super(skipTraversal: true);

  static ShortcutCapture? _current;
  final ValueChanged<String> _accept;

  void start() {
    _current = this;
    unawaited(DesktopHost.captureShortcuts(true));
    requestFocus();
  }

  void finish() {
    if (_current != this) return;
    _current = null;
    unawaited(DesktopHost.captureShortcuts(false));
  }

  @override
  void dispose() {
    finish();
    super.dispose();
  }

  static bool handle(MethodCall call, WidgetRef ref) {
    final captured = call.method == 'capturedShortcut';
    final editor = _current;
    // A local key press can already be queued when the editor opens.
    if (!captured &&
        (editor == null || call.arguments != AppDictationFocus.id)) {
      return false;
    }
    final action = switch (captured ? call.arguments : call.method) {
      'press' => DesktopShortcutAction.dictate,
      'show' => DesktopShortcutAction.show,
      'shortcutPause' => DesktopShortcutAction.pause,
      'shortcutDiscard' => DesktopShortcutAction.discard,
      _ => null,
    };
    if (action == null) return captured;
    // Setup can already have registered keys while dictation is still off.
    final options = ref.read(desktopProvider).asData?.value;
    final value = options?.preferences.shortcut(action);
    if (value != null && value.isNotEmpty) editor?._accept(value);
    return true;
  }
}
