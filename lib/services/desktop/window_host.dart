import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The frame is available during startup and recovery, before dictation binds.
abstract final class WindowHost {
  static const _channel = OptionalMethodChannel('app/window');
  static void Function(bool)? _listener;
  static final _reduced = ValueNotifier(false);
  static ValueListenable<bool> get reducedMotion => _reduced;

  // Windows does not currently pass this flag through the engine. GTK can
  // also disable animations independently of the desktop settings portal.
  static Future<void> readMotion() async {
    final value = await _channel.invokeMethod<bool>('reducedMotion');
    if (value != null) _reduced.value = value;
  }

  static void Function() listen(
    void Function(bool) changed,
    void Function(bool) squareCorners,
  ) {
    _listener = changed;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'maximized' && call.arguments is bool) {
        changed(call.arguments as bool);
      } else if (call.method == 'squareCorners' && call.arguments is bool) {
        squareCorners(call.arguments as bool);
      } else if (call.method == 'reducedMotion' && call.arguments is bool) {
        _reduced.value = call.arguments as bool;
      }
    });
    return () {
      // The outgoing launch screen can still be fading out.
      if (!identical(_listener, changed)) return;
      _listener = null;
      _channel.setMethodCallHandler(null);
    };
  }

  /// Frame colors in ARGB and maximize target relative to the right edge,
  /// in logical pixels.
  static Future<bool?> configure({
    required double edge,
    required double size,
    required int background,
    required int outline,
  }) => _channel.invokeMethod<bool>('configure', {
    'right': edge + size + 1,
    'top': edge,
    'size': size,
    'background': background,
    'outline': outline,
  });

  static Future<void> drag() => _channel.invokeMethod<void>('drag');
  static Future<void> menu() => _channel.invokeMethod<void>('menu');
  static Future<void> minimize() => _channel.invokeMethod<void>('minimize');
  static Future<void> toggle() => _channel.invokeMethod<void>('toggle');
  static Future<void> close() => _channel.invokeMethod<void>('close');
}
