import '../../data/models/speech_preferences.dart';
import 'clean_dictation_client.dart';
import '../../data/models/remote_provider.dart';
import 'buffered_dictation_client.dart';
import 'google_live_transcription_client.dart';
import 'live_transcription.dart';
import 'openai_live_transcription_client.dart';

LiveTranscriptionClient createLiveTranscriptionClient(
  LiveTranscriptionConfig config,
) {
  if (!config.mode.streamsAudio) return BufferedDictationClient(config);
  final client = switch (config.provider) {
    RemoteProviderId.openai => OpenAiLiveTranscriptionClient(config),
    RemoteProviderId.google => GoogleLiveTranscriptionClient(config),
  };
  return config.speech.dictation == CleanupMode.off
      ? client
      : CleanDictationClient(client, config);
}
