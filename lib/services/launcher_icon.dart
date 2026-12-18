import 'dart:io';

import 'package:flutter/services.dart';

import '../core/platform.dart';
import '../data/models/app_accent.dart';
import 'desktop/appimage_launcher.dart';
import 'desktop/desktop_host.dart';
import 'desktop/linux_launcher_icon.dart';

Future<void> _pending = Future.value();

Future<bool> _linux(AppAccent accent) async {
  await DesktopHost.channel.invokeMethod<void>('launcherAccent', accent.id);
  final image = AppImageLauncher.current;
  if (image != null) return image.setAccent(accent);
  final home = LinuxLauncherIcon.userData;
  if (home != null) {
    return LinuxLauncherIcon(home, Platform.resolvedExecutable).package(accent);
  }
  return false;
}

/// Serialize Linux writes so the last persisted choice wins even on slow disks.
Future<bool> setLauncherIcon(AppAccent accent) async {
  const channel = MethodChannel('app/launcher_icon');
  try {
    if (isDesktop && Platform.isWindows) {
      await DesktopHost.channel.invokeMethod<void>('launcherAccent', accent.id);
      return false;
    }
    if (isDesktop) {
      final operation = _pending.then((_) => _linux(accent));
      _pending = operation.then<void>((_) {}, onError: (Object _) {});
      final updated = await operation;
      final desktops = Platform.environment['XDG_CURRENT_DESKTOP'] ?? '';
      return updated && desktops.toLowerCase().split(':').contains('gnome');
    }
    await channel.invokeMethod<void>('setAccent', accent.id);
  } on MissingPluginException {
    // Widget tests and detached engines have no launcher.
  }
  return false;
}
