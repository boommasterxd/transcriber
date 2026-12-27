import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/processing_speed.dart';
import '../data/models/speech_preferences.dart';
import 'connections_controller.dart';
import 'providers.dart';
import 'settings_controller.dart';

final speechPreferencesProvider =
    AsyncNotifierProvider<SpeechPreferencesController, SpeechPreferences>(
      SpeechPreferencesController.new,
    );

/// Only the settings UI writes preferences. Other engines read a fresh
/// snapshot from secure storage at the start of each transcription.
class SpeechPreferencesController extends AsyncNotifier<SpeechPreferences> {
  Future<void> _writes = Future.value();

  Future<void> get pendingWrites => _writes;

  @override
  Future<SpeechPreferences> build() {
    final repository = ref.watch(settingsRepositoryProvider);
    return ref.read(settingsControllerProvider).onboarded
        ? repository.speechPreferences()
        : repository.setupSpeechPreferences();
  }

  /// Save the initial defaults after any choices made during setup.
  Future<bool> finishSetup() async {
    await future;
    return _save((value) => value, onlyIfFresh: true);
  }

  Future<bool> setSpeed(
    RemoteStage stage,
    RemoteModelSelection model,
    ProcessingSpeed speed,
  ) => _save((current) {
    final settings = ref.read(settingsControllerProvider);
    final active = current.forProvider(settings.asrProvider);
    final selected = switch (stage) {
      RemoteStage.transcription => (
        provider: settings.asrProvider,
        modelId: settings.asrModelId(settings.asrProvider),
      ),
      RemoteStage.summary =>
        settings.summarizeEnabled
            ? (
                provider: settings.summaryProvider,
                modelId: settings.summaryModelId(settings.summaryProvider),
              )
            : null,
      RemoteStage.cleanup => active.advanced ? active.editor : null,
    };
    if (model != selected ||
        !supportsSpeed(stage, model.provider, model.modelId, speed)) {
      return null;
    }
    return current.copyWith(speeds: current.speeds.select(stage, model, speed));
  });

  Future<bool> setEditor(CleanupEditor editor, int revision) =>
      _save((current) {
        final connections = ref.read(connectionsControllerProvider.notifier);
        final active = current.forProvider(
          ref.read(settingsControllerProvider).asrProvider,
        );
        if (!active.advanced ||
            !connections.isConnected(editor.provider) ||
            connections.catalogRevision(editor.provider) != revision) {
          return null;
        }
        return current.copyWith(editor: editor);
      });

  Future<bool> setFormat(TranscriptFormat format) =>
      _save((current) => current.copyWith(format: format));

  Future<bool> setKeepScreenOn(bool enabled) =>
      _save((current) => current.copyWith(keepScreenOn: enabled));

  Future<bool> select(
    CleanupMode mode, {
    bool dictation = false,
    CleanupEditor? confirmed,
  }) => _save((current) {
    final provider = ref.read(settingsControllerProvider).asrProvider;
    final active = current.forProvider(provider);
    if (mode == CleanupMode.advanced &&
        (confirmed != active.selection(provider) ||
            !ref
                .read(connectionsControllerProvider.notifier)
                .isConnected(confirmed!.provider))) {
      return null;
    }
    final base = mode == CleanupMode.advanced ? active : current;
    return base.copyWith(
      cleanup: base.cleanup.copyWith(
        recordings: dictation ? null : mode,
        dictation: dictation ? mode : null,
      ),
      editor: mode == CleanupMode.advanced ? confirmed : null,
    );
  });

  Future<bool> changeWord({String? previous, String? next}) => _save((current) {
    final words = [...current.words];
    if (previous != null && !words.remove(previous)) return null;
    if (next != null) {
      if (next.length > SpeechPreferences.maxInputLength) return null;
      final added = current.newWords(next, replacing: previous);
      if (added.isEmpty ||
          !added.every(SpeechPreferences.valid) ||
          words.length + added.length > SpeechPreferences.maxWords ||
          (previous != null && added.length != 1)) {
        return null;
      }
      words.insertAll(0, added);
    }
    return current.copyWith(words: words);
  });

  Future<bool> _save(
    SpeechPreferences? Function(SpeechPreferences) change, {
    bool onlyIfFresh = false,
  }) {
    final pending = _writes.then((_) async {
      if (!ref.mounted) return false;
      final current = state.asData?.value;
      if (current == null) return false;
      if (onlyIfFresh && !identical(current, SpeechPreferences.fresh)) {
        return true;
      }
      final next = change(current);
      if (next == null) return false;
      try {
        await ref.read(settingsRepositoryProvider).saveSpeechPreferences(next);
        if (ref.mounted) state = AsyncData(next);
        return true;
      } catch (_) {
        if (ref.mounted) ref.invalidate(settingsWriteErrorProvider);
        return false;
      }
    });
    _writes = pending.then<void>((_) {});
    return pending;
  }
}
