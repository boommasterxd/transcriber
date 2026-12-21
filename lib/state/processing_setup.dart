part of 'processing_controller.dart';

/// Protect the source for the whole copy, including recovery after a failed save.
Future<StagedAudioRetention> _stageAudio(
  AudioCacheManager manager,
  ManagedAudioFile source,
  StagedAudioRetention? previous,
) async {
  manager.markActive(source);
  try {
    if (previous == null) return await manager.stageRetention(source);
    await previous.prepare();
    return previous;
  } finally {
    manager.markInactive(source);
  }
}

Future<ProcessingRequest> _prepareRequest(
  Ref ref,
  ProcessingInput input,
  RemoteCancellation cancellation,
  void Function(AppSettings) onSettings,
) async {
  cancellation.throwIfCancelled();
  final connections = ref.read(connectionsControllerProvider.notifier);
  final selection = input.settings == null
      ? ref.read(settingsControllerProvider.notifier).readCurrent()
      : Future.value(input.settings!);
  final preferences = input.approvedSpeech == null
      ? ref.read(settingsRepositoryProvider).speechPreferences()
      : Future.value(input.approvedSpeech!);

  // Share reads only within this run. Don't fetch an editor credential
  // until the speech settings authorize that provider.
  final keys = <RemoteProviderId, Future<String>>{};
  Future<String> key(RemoteProviderId provider) {
    cancellation.throwIfCancelled();
    return keys.putIfAbsent(provider, () => connections.apiKey(provider));
  }

  final resolved = selection.then((settings) {
    cancellation.throwIfCancelled();
    onSettings(settings);
    return settings;
  });
  final speech = (
    resolved,
    preferences,
  ).wait.then((pair) => pair.$2.forProvider(pair.$1.asrProvider));
  final (settings, stored, asr, summary, editor) = await (
    resolved,
    speech,
    resolved.then<String>(
      (s) => input.needsAudioUpload ? key(s.asrProvider) : '',
    ),
    resolved.then<String>(
      (s) => s.summarizeEnabled ? key(s.summaryProvider) : '',
    ),
    speech.then<String>(
      (s) => s.recordings == CleanupMode.advanced && s.editor != null
          ? key(s.editor!.provider)
          : '',
    ),
  ).wait;
  cancellation.throwIfCancelled();
  return ProcessingRequest(
    input: input,
    settings: settings,
    speech: stored,
    credentials: ProcessingCredentials(
      asrApiKey: asr,
      summaryApiKey: summary,
      editorApiKey: editor,
    ),
  );
}
