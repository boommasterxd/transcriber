import 'package:transcriber/data/models/speech_preferences.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/services/dictation/live_transcription.dart';
import 'package:transcriber/services/dictation/openai_live_transcription_client.dart';

import 'live_test_support.dart';

LiveClientTestHarness<OpenAiLiveTranscriptionClient> createOpenAiHarness({
  String modelId = 'gpt-live-transcribe',
  bool requireFinalSegments = false,
  List<String> words = const [],
  Duration finalizationTimeout = const Duration(seconds: 4),
}) => LiveClientTestHarness.create(
  (connector) => OpenAiLiveTranscriptionClient(
    LiveTranscriptionConfig(
      provider: RemoteProviderId.openai,
      modelId: modelId,
      requireFinalSegments: requireFinalSegments,
      credentials: const DictationCredentials('secret-openai-key'),
      languageCode: 'de',
      speech: SpeechPreferences(words: words),
    ),
    connector: connector.call,
    finalizationTimeout: finalizationTimeout,
  ),
);
