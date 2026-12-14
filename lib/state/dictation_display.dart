import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/catalog/dictation_evidence.dart';
import '../data/catalog/dictation_plan.dart';
import '../data/models/remote_provider.dart';
import '../data/models/speech_preferences.dart';
import '../services/dictation/live_transcription.dart';
import 'remote_models_provider.dart';
import 'settings_controller.dart';
import 'speech_preferences_controller.dart';

/// Read once per visible picker, never once per row. Android's other Flutter
/// engines publish their observations to the same encrypted cache.
final dictationDisplayProvider = Provider.autoDispose
    .family<
      DictationTarget Function(String),
      ({RemoteProviderId provider, bool pill})
    >((ref, query) {
      final source = dictationEvidenceProvider(query.provider);
      final lifecycle = AppLifecycleListener(
        onResume: () => ref.invalidate(source),
      );
      ref.onDispose(lifecycle.dispose);
      final evidence = ref.watch(source).value ?? const DictationEvidence();
      final settings = ref.watch(settingsControllerProvider);
      final preferences =
          ref.watch(speechPreferencesProvider).value ??
          const SpeechPreferences();
      final profile = LiveDictationModelCatalog.profile(
        settings,
        preferences,
        forProvider: query.provider,
        pill: query.pill,
      );
      return (id) =>
          evidence.display(evidence.plan(query.provider, id, profile));
    });
