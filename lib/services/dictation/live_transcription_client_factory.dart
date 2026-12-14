import '../../data/models/remote_provider.dart';
import '../../data/models/speech_preferences.dart';
import 'buffered_dictation_client.dart';
import 'clean_dictation_client.dart';
import 'google_live_transcription_client.dart';
import 'live_socket.dart';
import 'live_transcription.dart';
import 'openai_live_transcription_client.dart';

LiveTranscriptionClient createLiveTranscriptionClient(
  LiveTranscriptionConfig config, {
  LiveSocketConnector connector = connectLiveSocket,
}) {
  if (!config.mode.streamsAudio) return BufferedDictationClient(config);
  final client = switch (config.provider) {
    RemoteProviderId.openai => OpenAiLiveTranscriptionClient(
      config,
      connector: connector,
    ),
    RemoteProviderId.google => GoogleLiveTranscriptionClient(
      config,
      connector: connector,
    ),
  };
  if (config.smartTranscript) return client;
  final speech = config.speech;
  final cleanupAvailable =
      speech.dictation == CleanupMode.automatic ||
      (speech.dictation == CleanupMode.advanced &&
          speech.editor != null &&
          config.credentials.cleanup.isNotEmpty);
  return cleanupAvailable ? CleanDictationClient(client, config) : client;
}
