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
import '../transcription/transcript_formatter.dart';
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
    ProcessingInput input, {
    required Future<ProcessingRequest> Function() prepare,
    ProcessingCallbacks callbacks = const ProcessingCallbacks(),
  }) async {
    callbacks.throwIfCancelled();
    // Validate ownership before probing the file. The local reader can run
    // while settings and keys load, but an upload must wait for both checks.
    late ProcessingRequest request;
    Future<Duration?>? probe;
    try {
      await Future.wait<void>([
        prepare().then((value) {
          if (!identical(value.input, input)) {
            throw StateError('Processing input changed during preparation.');
          }
          _validateRequest(value);
          request = value;
        }),
        _cacheManager.validate(input.audio).then((_) {
          callbacks.throwIfCancelled();
          _cacheManager.markActive(input.audio);
          probe = _duration(input)..ignore();
        }),
      ]);
      callbacks.throwIfCancelled();
      return await _run(request, probe!, callbacks);
    } finally {
      // Cancellation or a failed settings read can precede the local probe.
      // Do not release its source while a native reader still owns it.
      final duration = probe;
      if (duration != null) {
        await duration.then<void>((_) {}, onError: (Object _) {});
        _cacheManager.markInactive(input.audio);
      }
    }
  }

  void _validateRequest(ProcessingRequest request) {
    final live = request.input.live;
    if (live != null &&
        !request.input.needsAudioUpload &&
        live.result == null) {
      if (live.noSpeech) {
        throw const EmptyTranscriptException('No speech detected.', live: true);
      }
      throw RemoteApiException(request.strings.recordingLiveRetry);
    }
    _validateCredentials(request);
  }

  Future<TranscriptNote> _run(
    ProcessingRequest request,
    Future<Duration?> duration,
    ProcessingCallbacks callbacks,
  ) async {
    final clients = RemoteClientScope(_clientBuilder);
    try {
      if (request.input.needsAudioUpload && _requiresDuration(request)) {
        final value = await duration;
        callbacks.throwIfCancelled();
        _validateTranscriptionDuration(request, value);
      }
      return await _process(
        request,
        duration,
        callbacks: callbacks,
        clients: clients,
      );
    } finally {
      clients.close();
    }
  }

  Future<Duration?> _duration(ProcessingInput input) async {
    final seconds = input.knownDurationSec;
    return seconds == null
        ? _metadata.duration(input.audioPath)
        : Duration(seconds: seconds);
  }

  bool _requiresDuration(ProcessingRequest request) {
    final settings = request.settings;
    final provider = settings.asrProvider;
    return provider == RemoteProviderId.google &&
        ProviderModelCapabilities.usesGeminiNativeTranscription(
          settings.asrModelId(provider),
        );
  }

  void _validateTranscriptionDuration(
    ProcessingRequest request,
    Duration? duration,
  ) {
    if (duration == null || duration <= Duration.zero) {
      throw RemoteApiException(request.strings.geminiAudioDurationUnknown);
    }
    if (duration > const Duration(hours: 1)) {
      throw RemoteApiException(request.strings.geminiAudioTooLong);
    }
  }

  void _validateCredentials(ProcessingRequest request) {
    if (request.input.needsAudioUpload &&
        request.credentials.asrApiKey.trim().isEmpty) {
      throw MissingApiKeyException(request.strings.connectFirst);
    }
    if (request.settings.summarizeEnabled &&
        request.credentials.summaryApiKey.trim().isEmpty) {
      throw MissingApiKeyException(request.strings.connectFirst);
    }
  }

  Future<TranscriptNote> _process(
    ProcessingRequest request,
    Future<Duration?> duration, {
    required ProcessingCallbacks callbacks,
    required RemoteClientScope clients,
  }) async {
    // Only the native Gemini route needs the duration before cloud work.
    // Keep the file active until the local reader also releases it.
    var seconds = 0;
    late TranscriptNote note;
    await Future.wait<void>([
      duration.then((value) {
        seconds = value?.inSeconds ?? 0;
      }),
      _transcribe(request, clients, callbacks).then((transcription) async {
        callbacks.throwIfCancelled();
        final draft = _assembleTranscript(request, transcription, seconds);
        note = request.settings.summarizeEnabled
            ? await _withSummary(
                request,
                draft,
                transcription.text,
                callbacks,
                clients,
              )
            : draft;
      }),
    ]);
    callbacks.throwIfCancelled();
    return note.durationSec == seconds
        ? note
        : note.copyWith(durationSec: seconds);
  }

  Future<TranscriptNote> _withSummary(
    ProcessingRequest request,
    TranscriptNote draft,
    String transcript,
    ProcessingCallbacks callbacks,
    RemoteClientScope clients,
  ) async {
    callbacks.onTranscript?.call(draft);
    callbacks.throwIfCancelled();
    callbacks.onStep?.call(ProcessingStep.summarizing);
    callbacks.throwIfCancelled();
    try {
      final summary = await _summarize(
        request,
        transcript,
        draft.title,
        callbacks,
        clients,
      );
      callbacks.throwIfCancelled();
      return _complete(draft, summary);
    } catch (_) {
      callbacks.throwIfCancelled();
      return draft.copyWith(summaryError: 'summary_failed');
    }
  }

  Future<TranscriptionResult> _recognize(
    ProcessingRequest request,
    RemoteClientScope clients,
    SpeechPreferences speech,
    RemoteCancellation? cancellation,
  ) async {
    final input = request.input;
    final prefix = input.live?.result;
    if (!input.needsAudioUpload) return prefix!;
    final settings = request.settings;
    final provider = settings.asrProvider;
    final service = RemoteTranscriptionService(
      clients.open(provider, request.credentials.asrApiKey),
      settings.asrModelId(provider),
      speech,
    );
    try {
      final result = await service.transcribe(
        input.audioPath,
        languageCode: settings.transcriptionLanguage.code,
        cancellation: cancellation,
        tail: input.live?.tail,
      );
      if (prefix == null) return result;
      final rest = result.text.trim();
      if (rest.isEmpty) return prefix;
      final space = RegExp(r'^[.,!?;:]').hasMatch(rest) ? '' : ' ';
      final text = '${prefix.text}$space$rest';
      return TranscriptionResult(
        text: text,
        segments: [TranscriptLine(text: text)],
      );
    } on EmptyTranscriptException {
      // Silence after the live boundary does not invalidate earlier speech.
      if (prefix != null) return prefix;
      rethrow;
    }
  }

  Future<TranscriptionResult> _transcribe(
    ProcessingRequest request,
    RemoteClientScope clients,
    ProcessingCallbacks callbacks,
  ) async {
    callbacks.throwIfCancelled();
    callbacks.onStep?.call(ProcessingStep.transcribing);
    callbacks.throwIfCancelled();
    final cancellation = callbacks.cancellation;
    final settings = request.settings;
    final provider = settings.asrProvider;
    final speech = request.speech.forProvider(provider);
    final editorKey = request.credentials.editorApiKey;
    final mode =
        speech.recordings == CleanupMode.advanced && editorKey.trim().isEmpty
        ? CleanupMode.automatic
        : speech.recordings;
    final result = await _recognize(
      request,
      clients,
      speech.copyWith(cleanup: speech.cleanup.copyWith(recordings: mode)),
      cancellation,
    );
    cancellation?.throwIfCancelled();
    if (result.text.trim().isEmpty) {
      throw const EmptyTranscriptException('No speech detected.');
    }
    var text = result.text;
    if (mode == CleanupMode.advanced) {
      callbacks.onStep?.call(ProcessingStep.cleaning);
      final editor = speech.editor!;
      text = await TextCleanup(
        speech,
        clients.open(editor.provider, editorKey),
      ).refine(text, cancellation);
    }
    final cleaned = await TranscriptFormatter(speech.format)
        .formatRecording(text);
    cancellation?.throwIfCancelled();
    if (cleaned == result.text) return result;
    return TranscriptionResult(
      text: cleaned,
      segments: [TranscriptLine(text: cleaned)],
    );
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
        metadata: draft.metadata.copyWith(
          title: summary.title.isEmpty ? draft.title : summary.title,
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
    int durationSec,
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
        durationSec: durationSec,
        createdAt: _now(),
      ),
      origins: NoteOrigins(
        asrIsLocal: false,
        summaryIsLocal: false,
        asrName: request.input.live?.model ?? profile.asr.name,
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

  String _fallbackTitle(ProcessingRequest request) {
    if (request.input.source == NoteSource.recording) {
      return request.strings.recordingLabel;
    }
    final name = request.input.audio.displayName;
    return name.isEmpty ? request.strings.voiceNote : name;
  }

  String _speaker(NoteSource source, AppStrings strings) => switch (source) {
    NoteSource.recording => strings.ownRecording,
    NoteSource.file => strings.tabFile,
    NoteSource.shared => strings.voiceNote,
  };
}
