import 'package:flutter/services.dart';

import '../data/models/app_accent.dart';

/// Applies the saved color to the launcher's adaptive icon.
Future<void> setLauncherIcon(AppAccent accent) async {
  const channel = MethodChannel('app/launcher_icon');
  try {
    await channel.invokeMethod<void>('setAccent', accent.id);
  } on MissingPluginException {
    // Widget tests and detached engines have no Android launcher.
  }
}
