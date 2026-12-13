import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/services/dictation/live_transcription.dart';
import 'package:transcriber/services/dictation/openai_live_transcription_client.dart';

import 'live_test_support.dart';

LiveClientTestHarness<OpenAiLiveTranscriptionClient> createOpenAiHarness({
  String modelId = 'gpt-live-transcribe',
  bool requireFinalSegments = false,
  Duration finalizationTimeout = const Duration(seconds: 4),
}) => LiveClientTestHarness.create(
  (connector) => OpenAiLiveTranscriptionClient(
    LiveTranscriptionConfig(
      provider: RemoteProviderId.openai,
      modelId: modelId,
      requireFinalSegments: requireFinalSegments,
      apiKey: 'secret-openai-key',
      languageCode: 'de',
    ),
    connector: connector.call,
    finalizationTimeout: finalizationTimeout,
  ),
);
