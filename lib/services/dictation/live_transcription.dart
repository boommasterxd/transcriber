import 'dart:typed_data';

import '../../data/catalog/dictation_mode.dart';
import '../../data/catalog/dictation_plan.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/remote_provider.dart';
import '../../data/models/speech_preferences.dart';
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

/// Resolve the dictation endpoint without changing the saved file model.
abstract final class LiveDictationModelCatalog {
  static DictationProfile profile(
    AppSettings settings,
    SpeechPreferences preferences, {
    required bool pill,
    RemoteProviderId? forProvider,
  }) {
    final provider = forProvider ?? settings.asrProvider;
    return (
      language: languageCodeFor(provider, settings.transcriptionLanguage),
      cleanup: preferences.forProvider(provider).dictation,
      pill: pill,
      vocabulary: preferences.words.isNotEmpty,
    );
  }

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
    required String modelId,
    required this.credentials,
    required this.languageCode,
    this.requireFinalSegments = false,
    this.speech = const SpeechPreferences(),
  }) : fileId = modelId,
       target = null,
       inspectSetup = false,
       observed = null;

  LiveTranscriptionConfig._resolved(
    LiveTranscriptionConfig source,
    this.target,
    this.inspectSetup,
    this.observed,
  ) : provider = source.provider,
      fileId = source.fileId,
      credentials = inspectSetup && source.speech.words.isNotEmpty
          ? DictationCredentials(source.apiKey)
          : source.credentials,
      languageCode = source.languageCode,
      requireFinalSegments = source.requireFinalSegments,
      speech = inspectSetup && source.speech.words.isNotEmpty
          ? SpeechPreferences(
              cleanup: CleanupModes(dictation: source.speech.dictation),
              format: source.speech.format,
            )
          : source.speech;

  final RemoteProviderId provider;
  final String fileId;
  final DictationTarget? target;
  final bool inspectSetup;
  final void Function(DictationFeature feature)? observed;
  String get modelId => target?.id ?? DictationMode.modelFor(provider, fileId);
  final DictationCredentials credentials;
  String get apiKey => credentials.transcription;
  final String? languageCode;
  final bool requireFinalSegments;
  final SpeechPreferences speech;

  DictationMode get mode =>
      target?.mode ?? DictationMode.forModel(provider, fileId);

  DictationProfile get profile => (
    language: languageCode,
    cleanup: speech.dictation,
    pill: requireFinalSegments,
    vocabulary: speech.words.isNotEmpty,
  );

  LiveTranscriptionConfig resolve(
    DictationTarget endpoint, {
    required bool inspect,
    required void Function(DictationFeature) record,
  }) => LiveTranscriptionConfig._resolved(this, endpoint, inspect, record);

  // SMART revises the full transcript on each turn. Only a keyboard with
  // an editable composing range can apply those revisions safely.
  bool get smartTranscript =>
      provider == RemoteProviderId.google &&
      (target?.smart ?? (mode == DictationMode.live)) &&
      !requireFinalSegments &&
      speech.dictation == CleanupMode.automatic;

  int get sampleRate => captureRate(provider, mode);

  static int captureRate(RemoteProviderId provider, DictationMode mode) =>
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

  /// Complete connection transcript in SMART mode, one segment otherwise.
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

/// A burst of locally buffered audio must not exhaust the socket send queue.
abstract interface class AudioBackpressure {
  Future<void> get writesDrained;
}

Future<void> drainLiveAudio(LiveTranscriptionClient client) =>
    client is AudioBackpressure
    ? (client as AudioBackpressure).writesDrained
    : Future.value();
