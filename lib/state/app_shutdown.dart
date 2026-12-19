import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/dictation_cache.dart';
import 'connections_controller.dart';
import 'feature_tips_controller.dart';
import 'notes_controller.dart';
import 'processing_controller.dart';
import 'settings_controller.dart';
import 'speech_preferences_controller.dart';
import 'wayland_paste_controller.dart';

/// Only the bootstrap owner may close the database and finish the native host.
final closeBootstrappedAppProvider = Provider<Future<void> Function()>((ref) {
  throw StateError('This app has no explicit shutdown.');
});

Future<void> drainAppWork(ProviderContainer container) async {
  try {
    if (container.read(processingControllerProvider.exists)) {
      await container.read(processingControllerProvider.notifier).close();
    }
  } finally {
    // Processing can enqueue a final note or settings write before it exits.
    await Future.wait<void>([
      if (container.read(settingsControllerProvider.exists))
        container.read(settingsControllerProvider.notifier).close(),
      if (container.read(notesControllerProvider.exists))
        container.read(notesControllerProvider.notifier).close(),
    ]);
  }
}

final resetDesktopProvider = Provider<Future<void> Function()>((ref) {
  throw StateError('No desktop reset owner');
});

/// Call after draining processing, before disposing the provider scope.
Future<void> drainResetWrites(ProviderContainer container) async {
  await Future.wait([
    if (container.read(connectionsControllerProvider.exists))
      container.read(connectionsControllerProvider.notifier).prepareForReset(),
    if (container.read(waylandPasteProvider.exists))
      container.read(waylandPasteProvider.notifier).pendingWrites,
    if (container.read(featureTipsProvider.exists))
      container.read(featureTipsProvider.notifier).pendingWrites,
    if (container.read(speechPreferencesProvider.exists))
      container.read(speechPreferencesProvider.notifier).pendingWrites,
  ]);
  await DictationCache.drain();
}
