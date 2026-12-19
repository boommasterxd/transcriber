part of 'processing_controller.dart';

Future<ProcessingRequest> _prepareRequest(
  Ref ref,
  ProcessingInput input,
  AppSettings settings,
  RemoteCancellation cancellation,
) async {
  cancellation.throwIfCancelled();
  final connections = ref.read(connectionsControllerProvider.notifier);
  // Share reads only within this run. Don't fetch an editor credential
  // until the speech settings authorize that provider.
  final keys = <RemoteProviderId, Future<String>>{};
  Future<String> key(RemoteProviderId provider) =>
      keys.putIfAbsent(provider, () => connections.apiKey(provider));

  final (stored, asr, summary) = await (
    input.approvedSpeech == null
        ? ref.read(settingsRepositoryProvider).speechPreferences()
        : Future.value(input.approvedSpeech!),
    input.needsAudioUpload ? key(settings.asrProvider) : Future.value(''),
    settings.summarizeEnabled
        ? key(settings.summaryProvider)
        : Future.value(''),
  ).wait;
  cancellation.throwIfCancelled();
  final speech = stored.forProvider(settings.asrProvider);
  final editor = speech.recordings == CleanupMode.advanced
      ? speech.editor
      : null;
  return ProcessingRequest(
    input: input,
    settings: settings,
    speech: speech,
    credentials: ProcessingCredentials(
      asrApiKey: asr,
      summaryApiKey: summary,
      editorApiKey: editor == null ? '' : await key(editor.provider),
    ),
  );
}
