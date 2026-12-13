import 'package:uuid/uuid.dart';

import '../../core/l10n/app_strings.dart';
import '../../data/models/processing_speed.dart' show RemoteStage;
import '../../data/models/remote_provider.dart';
import '../../data/models/speech_preferences.dart';
import '../../data/models/transcript_note.dart';
import '../../data/models/transcription_result.dart';
import '../audio/audio_metadata.dart';
import '../remote/provider_model_capabilities.dart';
import '../remote/remote_client_factory.dart';
import '../remote/remote_http.dart';
import '../service_exceptions.dart';
import '../storage/audio_cache_manager.dart';
import '../summarization/remote_summarization_service.dart';
import '../summarization/summary_result.dart';
import '../transcription/remote_transcription_service.dart';
import '../transcription/text_cleanup.dart';
import 'processing_profile.dart';
import 'processing_request.dart';

export '../remote/remote_client_factory.dart' show ProviderClientBuilder;
export 'processing_request.dart'
    show
        ProcessingCallbacks,
        ProcessingCredentials,
        ProcessingInput,
        ProcessingRequest,
        ProcessingStep,
        ProcessingStepCallback;

/// Orchestrates the independent cloud transcription and summary stages.
final class ProcessingPipeline {
  ProcessingPipeline({
    AudioMetadata? metadata,
    AudioCacheManager? cacheManager,
    ProviderClientBuilder? clientBuilder,
    DateTime Function()? now,
    Uuid? uuid,
  }) : _metadata = metadata ?? const AudioMetadata(),
       _cacheManager = cacheManager ?? AudioCacheManager(),
       _clientBuilder = clientBuilder ?? RemoteClientFactory.create,
       _now = now ?? DateTime.now,
       _uuid = uuid ?? const Uuid();

  final AudioMetadata _metadata;
  final AudioCacheManager _cacheManager;
  final ProviderClientBuilder _clientBuilder;
  final DateTime Function() _now;
  final Uuid _uuid;

  Future<TranscriptNote> process(
    ProcessingRequest request, {
    ProcessingCallbacks callbacks = const ProcessingCallbacks(),
  }) async {
    callbacks.throwIfCancelled();
    _validateCredentials(request);
    await _cacheManager.validate(request.input.audio);
    callbacks.throwIfCancelled();
    _cacheManager.markActive(request.input.audio);
    final clients = RemoteClientScope(_clientBuilder);
    try {
      final knownDurationSec = request.input.knownDurationSec;
      final duration = knownDurationSec == null
          ? await _metadata.duration(request.input.audioPath)
          : Duration(seconds: knownDurationSec);
      callbacks.throwIfCancelled();
      _validateTranscriptionDuration(request, duration);
      return await _process(
        request.withKnownDuration(duration?.inSeconds ?? 0),
        callbacks: callbacks,
        clients: clients,
      );
    } finally {
      _cacheManager.markInactive(request.input.audio);
      clients.close();
    }
  }

  void _validateTranscriptionDuration(
    ProcessingRequest request,
    Duration? duration,
  ) {
    final settings = request.settings;
    final provider = settings.asrProvider;
    if (provider != RemoteProviderId.google ||
        !ProviderModelCapabilities.usesGeminiNativeTranscription(
          settings.asrModelId(provider),
        )) {
      return;
    }
    if (duration == null || duration <= Duration.zero) {
      throw RemoteApiException(request.strings.geminiAudioDurationUnknown);
    }
    if (duration > const Duration(hours: 1)) {
      throw RemoteApiException(request.strings.geminiAudioTooLong);
    }
  }

  void _validateCredentials(ProcessingRequest request) {
    if (request.credentials.asrApiKey.trim().isEmpty) {
      throw MissingApiKeyException(request.strings.connectFirst);
    }
    if (request.settings.summarizeEnabled &&
        request.credentials.summaryApiKey.trim().isEmpty) {
      throw MissingApiKeyException(request.strings.connectFirst);
    }
  }

  Future<TranscriptNote> _process(
    ProcessingRequest request, {
    required ProcessingCallbacks callbacks,
    required RemoteClientScope clients,
  }) async {
    callbacks.onStep?.call(ProcessingStep.transcribing);
    callbacks.throwIfCancelled();
    final transcription = await _transcribe(request, clients, callbacks);
    callbacks.throwIfCancelled();
    final draft = _assembleTranscript(request, transcription);
    if (!request.settings.summarizeEnabled) return draft;

    callbacks.onTranscript?.call(draft);
    callbacks.onStep?.call(ProcessingStep.summarizing);
    callbacks.throwIfCancelled();
    try {
      final summary = await _summarize(
        request,
        transcription.text,
        draft.title,
        callbacks,
        clients,
      );
      callbacks.throwIfCancelled();
      return _complete(draft, summary);
    } catch (error) {
      callbacks.throwIfCancelled();
      return draft.copyWith(summaryError: _summaryError(error, request));
    }
  }

  String _summaryError(Object error, ProcessingRequest request) {
    final message = error is ServiceException
        ? error.message
        : 'The summary could not be generated.';
    return sanitizeRemoteErrorMessage(
      message,
      secrets: [
        request.credentials.editorApiKey,
        request.credentials.summaryApiKey,
        request.credentials.asrApiKey,
      ],
    );
  }

  Future<TranscriptionResult> _transcribe(
    ProcessingRequest request,
    RemoteClientScope clients,
    ProcessingCallbacks callbacks,
  ) async {
    final cancellation = callbacks.cancellation;
    final settings = request.settings;
    final provider = settings.asrProvider;
    final client = clients.open(provider, request.credentials.asrApiKey);
    final speech = request.speech.forProvider(provider);
    final editorKey = request.credentials.editorApiKey;
    final mode =
        speech.recordings == CleanupMode.advanced && editorKey.trim().isEmpty
        ? CleanupMode.off
        : speech.recordings;
    final result =
        await RemoteTranscriptionService(
          client,
          settings.asrModelId(provider),
          speech.copyWith(recordings: mode),
        ).transcribe(
          request.input.audioPath,
          languageCode: settings.transcriptionLanguage.code,
          cancellation: cancellation,
        );
    cancellation?.throwIfCancelled();
    if (mode == CleanupMode.off || result.text.trim().isEmpty) return result;
    if (mode == CleanupMode.advanced) {
      callbacks.onStep?.call(ProcessingStep.cleaning);
    }
    final cleaned = await _clean(
      result.text,
      speech,
      clients,
      editorKey,
      cancellation,
    );
    if (cleaned == result.text) return result;
    return TranscriptionResult(
      text: cleaned,
      segments: [TranscriptLine(text: cleaned)],
    );
  }

  Future<String> _clean(
    String text,
    SpeechPreferences speech,
    RemoteClientScope clients,
    String editorKey,
    RemoteCancellation? cancellation,
  ) {
    if (speech.recordings == CleanupMode.automatic) {
      return TextCleanup.cleanRecording(text);
    }
    final editor = speech.editor!;
    return TextCleanup(
      speech,
      clients.open(editor.provider, editorKey),
    ).refine(text, cancellation);
  }

  Future<SummaryResult> _summarize(
    ProcessingRequest request,
    String transcript,
    String fallbackTitle,
    ProcessingCallbacks callbacks,
    RemoteClientScope clients,
  ) {
    final settings = request.settings;
    final client = clients.open(
      settings.summaryProvider,
      request.credentials.summaryApiKey,
    );
    final model = settings.summaryModelId(settings.summaryProvider);
    return RemoteSummarizationService(
      client: client,
      apiModelId: model,
      fallbackTitle: fallbackTitle,
      speed: request.speech.speeds.forModel(
        RemoteStage.summary,
        settings.summaryProvider,
        model,
      ),
    ).summarize(
      transcript,
      german: settings.language == AppLanguage.de,
      cancellation: callbacks.cancellation,
    );
  }

  TranscriptNote _complete(TranscriptNote draft, SummaryResult summary) =>
      TranscriptNote(
        metadata: NoteMetadata(
          id: draft.id,
          title: summary.title.isEmpty ? draft.title : summary.title,
          speaker: draft.speaker,
          source: draft.source,
          durationSec: draft.durationSec,
          createdAt: draft.createdAt,
        ),
        origins: draft.origins,
        content: NoteContent(
          gist: summary.gist,
          points: summary.points,
          todos: summary.todos.map((text) => TodoItem(text: text)).toList(),
          transcript: draft.transcript,
        ),
        titleIsAiGenerated: summary.titleIsAiGenerated,
      );

  TranscriptNote _assembleTranscript(
    ProcessingRequest request,
    TranscriptionResult transcription,
  ) {
    final settings = request.settings;
    final profile = ProcessingProfile.resolve(settings);
    final noSummary = !settings.summarizeEnabled;
    return TranscriptNote(
      metadata: NoteMetadata(
        id: _uuid.v4(),
        title: _fallbackTitle(request),
        speaker: _speaker(request.input.source, request.strings),
        source: request.input.source,
        durationSec: request.input.knownDurationSec ?? 0,
        createdAt: _now(),
      ),
      origins: NoteOrigins(
        asrIsLocal: false,
        summaryIsLocal: false,
        asrName: profile.asr.name,
        asrSub: profile.asr.providerName,
        llmName: noSummary ? request.strings.summaryOff : profile.summary.name,
        llmSub: noSummary ? '' : profile.summary.providerName,
      ),
      content: NoteContent(
        gist: '',
        points: const [],
        todos: const [],
        transcript: transcription.segments,
      ),
      titleIsAiGenerated: false,
    );
  }

  String _fallbackTitle(ProcessingRequest request) =>
      switch (request.input.source) {
        NoteSource.recording => request.strings.recordingLabel,
        NoteSource.file || NoteSource.shared =>
          request.input.audioPath.split('/').last.isEmpty
              ? request.strings.voiceNote
              : request.input.audioPath.split('/').last,
      };

  String _speaker(NoteSource source, AppStrings strings) => switch (source) {
    NoteSource.recording => strings.ownRecording,
    NoteSource.file => strings.tabFile,
    NoteSource.shared => strings.voiceNote,
  };
}
