import 'dart:typed_data';

import '../../data/models/app_settings.dart';
import '../../data/models/remote_provider.dart';
import '../../data/models/transcription_language.dart';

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

/// Selects a compatible streaming model for the saved transcription choice.
abstract final class LiveDictationModelCatalog {
  static String modelFor(AppSettings settings) {
    final provider = settings.asrProvider;
    return switch ((provider, settings.asrModelId(provider))) {
      (RemoteProviderId.openai, _) => 'gpt-live-transcribe',
      (RemoteProviderId.google, 'gemini-3.5-transcribe') =>
        'gemini-3.5-transcribe-live',
      (RemoteProviderId.google, _) => 'gemini-transcribe-live-1',
    };
  }

  static int sampleRateFor(RemoteProviderId provider) =>
      provider == RemoteProviderId.openai ? 24000 : 16000;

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

class LiveTranscriptionConfig {
  const LiveTranscriptionConfig({
    required this.provider,
    required this.modelId,
    required this.apiKey,
    required this.languageCode,
  });

  final RemoteProviderId provider;
  final String modelId;
  final String apiKey;
  final String? languageCode;

  int get sampleRate => LiveDictationModelCatalog.sampleRateFor(provider);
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
