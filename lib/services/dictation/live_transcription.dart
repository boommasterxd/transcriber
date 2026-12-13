import 'dart:typed_data';

import '../../data/catalog/dictation_mode.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/remote_provider.dart';
import '../../data/models/transcription_language.dart';
import '../../data/models/speech_preferences.dart';

abstract final class LiveTranscriptionLimits {
  static const maximumFrameBytes = 5 * 1024 * 1024;
  static const maximumTranscriptCharacters = 250000;
  static const maximumPartialItems = 8;
  static const maximumItemIdCharacters = 256;

  // App limits leave time for finalization before Gemini Live's connection
  // and model audio limits. They apply to both providers across reconnects.
  static const maximumSessionDuration = Duration(minutes: 8);
  static const maximumIdleDuration = Duration(minutes: 1);

  static int maximumPcmBytes(int sampleRate) =>
      maximumSessionDuration.inSeconds * sampleRate * 2; // Mono PCM16.
}

/// Only OpenAI's default file model has a dedicated dictation counterpart.
abstract final class LiveDictationModelCatalog {
  static String modelFor(AppSettings settings) => switch ((
    settings.asrProvider,
    settings.asrModelId(settings.asrProvider),
  )) {
    (RemoteProviderId.openai, 'gpt-transcribe') => 'gpt-live-transcribe',
    (_, final model) => model,
  };

  static String? languageCodeFor(
    RemoteProviderId provider,
    TranscriptionLanguage language,
  ) {
    if (language == TranscriptionLanguage.auto) return null;
    if (provider == RemoteProviderId.openai) return language.code;
    return switch (language) {
      TranscriptionLanguage.de => 'de-DE',
      TranscriptionLanguage.en => 'en-US',
      TranscriptionLanguage.auto => null,
    };
  }
}

final class LiveConnectionException implements Exception {
  const LiveConnectionException(this.code);

  final String code;
}

final class DictationCredentials {
  const DictationCredentials(this.transcription, {this.cleanup = ''});
  final String transcription;
  final String cleanup;
}

class LiveTranscriptionConfig {
  const LiveTranscriptionConfig({
    required this.provider,
    required this.modelId,
    required this.credentials,
    required this.languageCode,
    this.requireFinalSegments = false,
    this.speech = const SpeechPreferences(),
  });

  final RemoteProviderId provider;
  final String modelId;
  final DictationCredentials credentials;
  String get apiKey => credentials.transcription;
  String get editorApiKey => credentials.cleanup;
  final String? languageCode;
  final bool requireFinalSegments;
  final SpeechPreferences speech;

  DictationMode get mode => DictationMode.forModel(provider, modelId);

  int get sampleRate =>
      mode.streamsAudio && provider == RemoteProviderId.openai ? 24000 : 16000;
}

sealed class LiveTranscriptionEvent {
  const LiveTranscriptionEvent();
}

final class LiveTranscriptionReady extends LiveTranscriptionEvent {
  const LiveTranscriptionReady();
}

final class LiveTranscriptionPartial extends LiveTranscriptionEvent {
  const LiveTranscriptionPartial(this.text);
  final String text;
}

final class LiveTranscriptionFinal extends LiveTranscriptionEvent {
  const LiveTranscriptionFinal(this.text);
  final String text;
}

final class LiveTranscriptionDisconnected extends LiveTranscriptionEvent {
  const LiveTranscriptionDisconnected();
}

final class LiveTranscriptionFailure extends LiveTranscriptionEvent {
  const LiveTranscriptionFailure(this.code);
  final String code;
}

abstract interface class LiveTranscriptionClient {
  Stream<LiveTranscriptionEvent> get events;

  Future<void> connect();
  void addAudio(Uint8List pcm);
  Future<void> finish();
  Future<void> close();
}

typedef LiveTranscriptionClientFactory = LiveTranscriptionClient Function(
  LiveTranscriptionConfig config,
);
