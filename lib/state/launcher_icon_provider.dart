import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/launcher_icon.dart';
import 'settings_controller.dart';

/// Reconcile the Android alias on startup and only after a persisted color change.
final launcherIconProvider = FutureProvider<void>((ref) {
  final accent = ref.watch(
    settingsControllerProvider.select((settings) => settings.accent),
  );
  return setLauncherIcon(accent);
}, retry: (_, _) => null);
