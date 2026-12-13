import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/data/database/app_database.dart';
import 'package:transcriber/data/models/app_settings.dart';
import 'package:transcriber/data/models/processing_speed.dart'
    show ProcessingSpeeds, RemoteStage;
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/data/models/speech_preferences.dart';
import 'package:transcriber/data/models/transcript_note.dart';
import 'package:transcriber/data/models/transcription_result.dart';
import 'package:transcriber/data/repositories/notes_repository.dart';
import 'package:transcriber/services/audio/audio_metadata.dart';
import 'package:transcriber/services/processing/processing_pipeline.dart';
import 'package:transcriber/services/processing/processing_profile.dart';
import 'package:transcriber/services/remote/remote_api_client.dart';
import 'package:transcriber/services/service_exceptions.dart';
import 'package:transcriber/services/storage/audio_cache_manager.dart';
import 'package:transcriber/services/storage/managed_audio_file.dart';
import 'package:transcriber/services/storage/storage_paths.dart';
import 'package:transcriber/state/note_summary_controller.dart';
import 'package:transcriber/state/processing_controller.dart';
import 'package:transcriber/state/settings_controller.dart';
import 'package:transcriber/state/providers.dart';

import 'state_test_fakes.dart';

part 'note_summary_cases.dart';
part 'processing_controller_commit_cases.dart';
part 'processing_controller_discard_cases.dart';
part 'processing_controller_reentry_cases.dart';

void main() {
  _registerNoteSummaryTests();
  _registerCredentialTests();
  _registerCommitTests();
  _registerDiscardTests();
  _registerRetryTests();
  _registerSummaryFailureTests();
  _registerRunningDiscardTests();
  _registerReplacementTests();
  _registerSpeechPreferenceTests();

  test(
    'rejects audio just over the Gemini Transcribe limit before upload',
    () async {
      final harness = await _Harness.create(
        metadata: const _LongAudioMetadata(),
      );
      addTearDown(harness.dispose);
      await harness.run(
        save: true,
        settings: AppSettings.initial(),
        knownDurationSec: null,
      );

      expect(harness.state.error, isA<RemoteApiException>());
      expect(harness.clientFactory.calls, isEmpty);
      expect(await harness.notesRepository.load(), isEmpty);
    },
  );
}

void _registerSpeechPreferenceTests() {
  test('uses the speech snapshot for transcription and summary', () async {
    final harness = await _Harness.create();
    addTearDown(harness.dispose);
    final settings = await harness.settingsRepository.load();
    final model = (
      provider: settings.summaryProvider,
      modelId: settings.summaryModelId(settings.summaryProvider),
    );
    harness.settingsRepository.speech = SpeechPreferences(
      words: const ['Nordlicht'],
      recordings: CleanupMode.automatic,
      speeds: const ProcessingSpeeds().select(
        RemoteStage.summary,
        model,
        ProcessingSpeed.fast,
      ),
    );
    harness.clientFactory.transcript = 'Ähm, ähm, Nordlicht .';

    await harness.run(save: true);

    expect(harness.clientFactory.upload!.speech.words, ['Nordlicht']);
    expect(harness.clientFactory.summarySpeed, ProcessingSpeed.fast);
    expect(harness.clientFactory.summaryInput, 'Nordlicht.');
    expect(
      (await harness.notesRepository.load()).single.fullTranscriptText,
      'Nordlicht.',
    );
  });

  test('a stored editor alone cannot start a cloud edit', () async {
    final harness = await _Harness.create();
    addTearDown(harness.dispose);
    harness.settingsRepository.speech = const SpeechPreferences(
      recordings: CleanupMode.advanced,
      editor: (provider: RemoteProviderId.openai, modelId: 'gpt-6-luna'),
    );
    final settings = await harness.settingsRepository.load();

    await harness.run(
      save: false,
      settings: settings.copyWith(
        summary: settings.summary.copyWith(enabled: false),
      ),
    );

    expect(harness.state.result!.fullTranscriptText, 'Transcript');
    expect(harness.clientFactory.calls, [(RemoteProviderId.openai, 'asr-key')]);
    expect(harness.clientFactory.summaryInput, isNull);
  });

  test(
    'an authorized edit uses its own model and reuses the transport',
    () async {
      final harness = await _Harness.create();
      addTearDown(harness.dispose);
      final settings = await harness.settingsRepository.load();
      harness.clientFactory.summaryResponse = '{"text":"Edited transcript."}';
      const editor = (provider: RemoteProviderId.openai, modelId: 'gpt-6-luna');

      final note = await harness.container
          .read(processingPipelineProvider)
          .process(
            ProcessingRequest(
              input: ProcessingInput(
                audio: ManagedAudioFile(
                  path: harness.staging.path,
                  ownership: AudioOwnership.temporary,
                ),
                source: NoteSource.file,
                knownDurationSec: 1,
              ),
              settings: settings.copyWith(
                summary: settings.summary.copyWith(enabled: false),
              ),
              credentials: const ProcessingCredentials(
                asrApiKey: 'asr-key',
                summaryApiKey: '',
                editorApiKey: 'asr-key',
              ),
              speech: const SpeechPreferences(
                recordings: CleanupMode.advanced,
                editor: editor,
              ),
            ),
          );

      expect(note.fullTranscriptText, 'Edited transcript.');
      expect(harness.clientFactory.summaryModel, editor.modelId);
      expect(harness.clientFactory.calls, [
        (RemoteProviderId.openai, 'asr-key'),
      ]);
      expect(harness.clientFactory.closes, 1);
    },
  );
}

void _registerSummaryFailureTests() {
  test('a failed summary saves the transcript without provider keys', () async {
    final harness = await _Harness.create();
    addTearDown(harness.dispose);
    harness.clientFactory.summaryError = const RemoteApiException(
      'Gemini error (400): Thinking is unavailable for summary-key.',
    );
    final summaryStarted = Completer<void>();
    final finishSummary = Completer<void>();
    harness.clientFactory.beforeStage = (stage, _) async {
      if (stage == ProcessingStep.summarizing) {
        summaryStarted.complete();
        await finishSummary.future;
      }
    };

    final processing = harness.run(save: true);
    await summaryStarted.future;
    final preview = harness.state.preview;
    try {
      expect(harness.state.running, isTrue);
      expect(harness.state.result, isNull);
      expect(preview?.fullTranscriptText, 'Transcript');
      expect(await harness.notesRepository.load(), isEmpty);
    } finally {
      finishSummary.complete();
      await processing;
    }

    expect(harness.state.hasError, isFalse);
    expect(harness.state.preview, isNull);
    expect(harness.clientFactory.calls, [
      (RemoteProviderId.openai, 'asr-key'),
      (RemoteProviderId.google, 'summary-key'),
    ]);
    final saved = (await harness.notesRepository.load()).single;
    expect(saved.id, preview!.id);
    expect(saved.fullTranscriptText, 'Transcript');
    expect(saved.summaryError, contains('Thinking'));
    expect(saved.summaryError, isNot(contains('summary-key')));
    expect(saved.gist, isEmpty);
    expect(await harness.staging.exists(), isFalse);
    expect(await File(saved.audioPath!).exists(), isTrue);
  });
}

void _registerCredentialTests() {
  test('uses the settings confirmed for the shared input', () async {
    final harness = await _Harness.create();
    addTearDown(harness.dispose);
    final confirmed = AppSettings.initial().copyWith(
      transcription: const TranscriptionSettings(
        provider: RemoteProviderId.google,
      ),
      summary: const SummarySettings(enabled: false),
      autoDeleteAudio: true,
    );

    await harness.run(save: false, settings: confirmed, knownDurationSec: 3600);
    expect(harness.state.settings, same(confirmed));
    expect(harness.settingsRepository.requestedProviders, [
      RemoteProviderId.google,
    ]);
    expect(harness.clientFactory.calls, [
      (RemoteProviderId.google, 'summary-key'),
    ]);
    expect(harness.state.result!.audioPath, isNull);
    await harness.controller.commit();
    expect((await harness.notesRepository.load()).single.audioPath, isNull);
    expect(await harness.staging.exists(), isFalse);
  });
}

void _registerDiscardTests() {
  test('current settings prevent an unwanted summary before discard', () async {
    final harness = await _Harness.create();
    addTearDown(harness.dispose);
    await harness.settingsRepository.update(
      (settings) =>
          settings.copyWith(summary: settings.summary.copyWith(enabled: false)),
    );
    await harness.run(save: false);

    expect(harness.state.settings?.summarizeEnabled, isFalse);
    expect(harness.clientFactory.calls, [(RemoteProviderId.openai, 'asr-key')]);
    await harness.controller.discardCurrent();

    expect(await harness.staging.exists(), isFalse);
    expect(await harness.retainedFiles(), isEmpty);
    expect(await harness.notesRepository.load(), isEmpty);
  });
}

final class _LongAudioMetadata extends AudioMetadata {
  const _LongAudioMetadata();

  @override
  Future<Duration> duration(String path) async =>
      const Duration(hours: 1, milliseconds: 1);
}

final class _Harness {
  const _Harness({
    required this.database,
    required this.root,
    required this.staging,
    required this.notesRepository,
    required this.clientFactory,
    required this.container,
  });

  final AppDatabase database;
  final Directory root;
  final File staging;
  FakeSettingsRepository get settingsRepository =>
      container.read(settingsRepositoryProvider) as FakeSettingsRepository;
  final _ObservingNotesRepository notesRepository;
  final _ClientFactory clientFactory;
  final ProviderContainer container;

  static Future<_Harness> create({
    bool summaryEnabled = true,
    AudioMetadata? metadata,
  }) async {
    final database = createTestDatabase();
    final settingsRepository = FakeSettingsRepository(database)
      ..keys.addAll({
        RemoteProviderId.openai: 'asr-key',
        RemoteProviderId.google: 'summary-key',
      });
    final root = await Directory.systemTemp.createTemp(
      'processing_state_test_',
    );
    final paths = StoragePaths(
      supportRoot: Directory('${root.path}/support'),
      cacheRoot: Directory('${root.path}/cache'),
    );
    final staging = File('${(await paths.importCacheDir()).path}/input.m4a');
    await staging.writeAsBytes([1, 2, 3]);
    final notesRepository = _ObservingNotesRepository(database);
    final cacheManager = AudioCacheManager(paths: Future.value(paths));
    final clientFactory = _ClientFactory();
    final pipeline = ProcessingPipeline(
      metadata: metadata,
      cacheManager: cacheManager,
      clientBuilder: clientFactory.create,
    );
    final settings = AppSettings.initial().copyWith(
      transcription: const TranscriptionSettings(
        provider: RemoteProviderId.openai,
      ),
      summary: SummarySettings(
        provider: RemoteProviderId.google,
        enabled: summaryEnabled,
      ),
      autoDeleteAudio: false,
    );
    await settingsRepository.save(settings);
    final container = ProviderContainer(
      overrides: [
        initialSettingsProvider.overrideWithValue(settings),
        initialConnectionsProvider.overrideWithValue(const {}),
        initialNotesProvider.overrideWithValue(const []),
        settingsRepositoryProvider.overrideWithValue(settingsRepository),
        notesRepositoryProvider.overrideWithValue(notesRepository),
        processingPipelineProvider.overrideWithValue(pipeline),
        summaryClientProvider.overrideWithValue(clientFactory.create),
        audioCacheManagerProvider.overrideWithValue(cacheManager),
      ],
    );
    return _Harness(
      database: database,
      root: root,
      staging: staging,
      notesRepository: notesRepository,
      clientFactory: clientFactory,
      container: container,
    );
  }

  ProcessingController get controller =>
      container.read(processingControllerProvider.notifier);
  ProcessingState get state => container.read(processingControllerProvider);
  Future<List<FileSystemEntity>> retainedFiles() async {
    final folder = Directory('${root.path}/support/audio/retained');
    return await folder.exists() ? folder.list().toList() : const [];
  }

  Future<void> run({
    required bool save,
    AudioOwnership ownership = AudioOwnership.temporary,
    AppSettings? settings,
    int? knownDurationSec = 1,
    Object? owner,
  }) => controller.run(
    ProcessingInput(
      audio: ManagedAudioFile(path: staging.path, ownership: ownership),
      source: NoteSource.file,
      knownDurationSec: knownDurationSec,
      settings: settings,
    ),
    save: save,
    owner: owner,
  );

  Future<void> dispose() async {
    container.dispose();
    await database.close();
    if (await root.exists()) await root.delete(recursive: true);
  }
}

final class _ObservingNotesRepository extends NotesRepository {
  _ObservingNotesRepository(super.database);

  int attempts = 0;
  bool failOnSave = false;
  Future<void>? gate;
  Completer<void>? started;
  TranscriptNote? attempted;

  @override
  Future<TranscriptNote> add(TranscriptNote note) async {
    await _beforeStore(note);
    return super.add(note);
  }

  @override
  Future<TranscriptNote> addWithStagedAudio(
    TranscriptNote note,
    Future<void> Function() promoteAudio,
  ) => super.addWithStagedAudio(note, () async {
    await promoteAudio();
    await _beforeStore(note);
  });

  Future<void> _beforeStore(TranscriptNote note) async {
    attempts++;
    attempted = note;
    started?.complete();
    await gate;
    if (failOnSave) throw StateError('synthetic persistence failure');
  }
}

final class _ClientFactory {
  final List<(RemoteProviderId, String)> calls = [];
  AudioUpload? upload;
  String transcript = 'Transcript';
  Object? summaryError;
  String? summaryResponse;
  String? summaryInput;
  String? summaryModel;
  ProcessingSpeed? summarySpeed;
  var closes = 0;
  Future<void> Function(ProcessingStep, RemoteCancellation?)? beforeStage;

  RemoteProviderClient create(RemoteProviderId provider, String apiKey) {
    calls.add((provider, apiKey));
    return _RemoteClient(this);
  }
}

final class _RemoteClient
    with TranscriptionProviderClient
    implements RemoteProviderClient {
  const _RemoteClient(this.factory);

  final _ClientFactory factory;

  @override
  void close() => factory.closes++;

  @override
  Future<TranscriptionResult> transcribeAudio(
    AudioUpload audio, {
    required String modelId,
    String? languageCode,
    RemoteCancellation? cancellation,
  }) async {
    await factory.beforeStage?.call(ProcessingStep.transcribing, cancellation);
    factory.upload = audio;
    return TranscriptionResult(
      text: factory.transcript,
      segments: [TranscriptLine(text: factory.transcript)],
    );
  }

  @override
  Future<String> summarize({
    required String systemPrompt,
    required String userPrompt,
    required String modelId,
    int? outputTokens,
    ProcessingSpeed speed = ProcessingSpeed.standard,
    RemoteCancellation? cancellation,
  }) async {
    await factory.beforeStage?.call(ProcessingStep.summarizing, cancellation);
    final failure = factory.summaryError;
    if (failure != null) throw failure;
    factory.summaryInput = userPrompt;
    factory.summaryModel = modelId;
    factory.summarySpeed = speed;
    return factory.summaryResponse ??
        '{"title":"Summary","gist":"Gist","points":[],"todos":[]}';
  }

  @override
  Future<List<RemoteModelInfo>> listModels({
    required bool forTranscription,
  }) async => const [];

  @override
  Future<ProviderModelCatalog> loadModelCatalog() async =>
      ProviderModelCatalog.openAi(const []);

  @override
  Future<void> testConnection() async {}
}
