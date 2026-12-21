import 'package:flutter/services.dart';

enum FieldDiscoveryHelp { general, terminal, gnome, gnomeEnabled }

/// One channel per application, including launches delivered to an existing
/// process. Never send provider keys or surrounding editor contents.
abstract final class DesktopHost {
  static const channel = MethodChannel('app/desktop');

  static Future<FieldDiscoveryHelp> fieldDiscoveryHelp() async {
    try {
      return switch (await channel.invokeMethod<String>('fieldDiscoveryHelp')) {
        'gnome' => FieldDiscoveryHelp.gnome,
        'gnomeEnabled' => FieldDiscoveryHelp.gnomeEnabled,
        'terminal' => FieldDiscoveryHelp.terminal,
        _ => FieldDiscoveryHelp.general,
      };
    } on PlatformException {
      return FieldDiscoveryHelp.general;
    } on MissingPluginException {
      return FieldDiscoveryHelp.general;
    }
  }

  static Future<bool> enableFieldDiscovery() async {
    try {
      return await channel.invokeMethod<bool>('enableFieldDiscovery') == true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<void> captureShortcuts(bool editing) async {
    try {
      await channel.invokeMethod<void>('captureShortcuts', editing);
    } on MissingPluginException {
      // Flutter-only hosts route key events directly to the focus node.
    }
  }

  static Future<bool> share(String text, String title) async {
    try {
      return await channel.invokeMethod<bool>('shareText', {
            'text': text,
            'title': title,
          }) ==
          true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<void> copy(String text) =>
      channel.invokeMethod<void>('copyText', text);

  static String _exit = 'quit';
  static Future<void> restartAfter(
    Future<void> Function() close, {
    bool updated = false,
  }) async {
    _exit = updated ? 'restartUpdated' : 'restart';
    try {
      await close();
    } finally {
      _exit = 'quit';
    }
  }

  static Future<void> quit() => channel.invokeMethod<void>(_exit);
  static Future<void> resetPill() => channel.invokeMethod<void>('resetPill');
  static Future<void> configureShortcuts() =>
      channel.invokeMethod<void>('configureShortcuts');
}
