part of 'processing_controller_test.dart';

void _registerLiveRecordingTests() {
  test(
    'long recordings upload only remaining audio and summarize once',
    _checkRecordingTail,
  );

  for (final success in [true, false]) {
    test('live result ($success) never starts a second audio upload', () async {
      final harness = await _Harness.create();
      addTearDown(harness.dispose);
      final settings = await harness.settingsRepository.load();
      const text = TranscriptionResult(
        text: 'First',
        segments: [TranscriptLine(text: 'First')],
      );
      final live = RecordingTranscript(
        settings,
        const SpeechPreferences(),
        success ? text : null,
      );
      await harness.controller.run(
        ProcessingInput(
          source: NoteSource.recording,
          knownDurationSec: 2,
          audio: ManagedAudioFile(
            path: harness.staging.path,
            ownership: AudioOwnership.temporary,
          ),
          settings: settings,
          live: live,
        ),
        save: false,
      );
      expect(harness.clientFactory.upload, isNull);
      if (success) {
        expect(harness.clientFactory.summaryInput, contains('First'));
      } else {
        expect(harness.clientFactory.calls, isEmpty);
        expect(harness.state.error, isA<RemoteApiException>());
      }
    });
  }
}

void _registerSpeechPreferenceTests() {
  _registerLiveRecordingTests();
  test('uses the speech snapshot for transcription and summary', () async {
    final harness = await _Harness.create();
    addTearDown(harness.dispose);
    final settings = await harness.settingsRepository.load();
    final model = (
      provider: settings.summaryProvider,
      modelId: settings.summaryModelId(settings.summaryProvider),
    );
    harness.settingsRepository.speech = SpeechPreferences(
      format: TranscriptFormat.structured,
      words: const ['Nordlicht'],
      speeds: const ProcessingSpeeds().select(
        RemoteStage.summary,
        model,
        ProcessingSpeed.fast,
      ),
    );
    harness.clientFactory.transcript = 'Ähm, ähm, Nordlicht . Wichtig: morgen.';

    await harness.run(save: true);

    expect(harness.clientFactory.upload!.speech.words, ['Nordlicht']);
    expect(harness.clientFactory.upload!.cleanup, CleanupMode.automatic);
    expect(harness.clientFactory.summarySpeed, ProcessingSpeed.fast);
    expect(
      harness.clientFactory.upload!.recognitionFormat,
      TranscriptFormat.structured,
    );
    expect(harness.clientFactory.calls, hasLength(2));
    const expected = 'Ähm, ähm, Nordlicht .\n\nWichtig: morgen.';
    expect(harness.clientFactory.summaryInput, expected);
    expect(
      (await harness.notesRepository.load()).single.fullTranscriptText,
      expected,
    );
  });

  test(
    'a disconnected cleanup provider leaves the transcript intact',
    () async {
      final harness = await _Harness.create();
      addTearDown(harness.dispose);
      harness.settingsRepository.keys.remove(RemoteProviderId.google);
      harness.settingsRepository.speech = const SpeechPreferences(
        cleanup: CleanupModes(recordings: CleanupMode.advanced),
        editor: (
          provider: RemoteProviderId.google,
          modelId: 'gemini-3.1-flash-lite',
        ),
      );
      final settings = await harness.settingsRepository.load();

      await harness.run(
        save: false,
        settings: settings.copyWith(
          summary: settings.summary.copyWith(enabled: false),
        ),
      );

      expect(harness.state.result!.fullTranscriptText, 'Transcript');
      expect(harness.clientFactory.calls, [
        (RemoteProviderId.openai, 'asr-key'),
      ]);
      expect(harness.clientFactory.summaryInput, isNull);
    },
  );
}

void _registerAdvancedCleanupTests() {
  test(
    'uses the confirmed editor even if saved speech settings change',
    () async {
      final harness = await _Harness.create(summaryEnabled: false);
      addTearDown(harness.dispose);
      final settings = await harness.settingsRepository.load();
      const editor = (
        provider: RemoteProviderId.google,
        modelId: 'gemini-3.1-flash-lite',
      );
      final approvedSpeech = SpeechPreferences(
        cleanup: const CleanupModes(recordings: CleanupMode.advanced),
        editor: editor,
        words: const ['Nordlicht'],
        speeds: const ProcessingSpeeds().select(
          RemoteStage.cleanup,
          editor,
          ProcessingSpeed.fast,
        ),
      );
      harness.clientFactory.summaryResponse = '{"text":"Edited transcript."}';

      await harness.controller.run(
        ProcessingInput(
          audio: ManagedAudioFile(
            path: harness.staging.path,
            ownership: AudioOwnership.temporary,
          ),
          source: NoteSource.file,
          knownDurationSec: 1,
          settings: settings,
          approvedSpeech: approvedSpeech,
        ),
        save: false,
      );

      expect(harness.state.result!.fullTranscriptText, 'Edited transcript.');
      expect(harness.clientFactory.upload!.speech.words, ['Nordlicht']);
      expect(harness.clientFactory.summarySpeed, ProcessingSpeed.fast);
      expect(harness.clientFactory.summaryModel, editor.modelId);
      expect(harness.clientFactory.calls, [
        (RemoteProviderId.openai, 'asr-key'),
        (RemoteProviderId.google, 'summary-key'),
      ]);
      expect(harness.clientFactory.closes, 2);
    },
  );

  test(
    'an authorized edit uses its own model and reuses the transport',
    () async {
      final harness = await _Harness.create();
      addTearDown(harness.dispose);
      final settings = await harness.settingsRepository.load();
      harness.clientFactory.summaryResponse = '{"text":"Edited transcript."}';
      const editor = (provider: RemoteProviderId.openai, modelId: 'gpt-6-luna');

      final input = ProcessingInput(
        audio: ManagedAudioFile(
          path: harness.staging.path,
          ownership: AudioOwnership.temporary,
        ),
        source: NoteSource.file,
        knownDurationSec: 1,
      );
      final note = await harness.container
          .read(processingPipelineProvider)
          .process(
            input,
            prepare: () async => ProcessingRequest(
              input: input,
              settings: settings.copyWith(
                summary: settings.summary.copyWith(enabled: false),
              ),
              credentials: const ProcessingCredentials(
                asrApiKey: 'asr-key',
                summaryApiKey: '',
                editorApiKey: 'asr-key',
              ),
              speech: const SpeechPreferences(
                cleanup: CleanupModes(recordings: CleanupMode.advanced),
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

Future<void> _checkRecordingTail() async {
  final harness = await _Harness.create();
  addTearDown(harness.dispose);
  final settings = await harness.settingsRepository.load();
  final file = harness.staging;
  harness.clientFactory.transcript = 'Milch.';
  const rest = [34, 0, 56, 0];
  await file.writeAsBytes([...waveHeader(6, 16000), 12, 0, ...rest]);
  final tail = await RecordingTail.inspect(
    file.path,
    RecordingLimits.headerBytes + 2,
    RecordingLimits.fromSettings(settings),
  );
  final live = RecordingTranscript(
    settings,
    SpeechPreferences.fresh.copyWith(format: TranscriptFormat.markdown),
    const TranscriptionResult(
      text: 'Einkaufsliste: Tee, Brot und',
      segments: [TranscriptLine(text: 'Einkaufsliste: Tee, Brot und')],
    ),
    tail: tail,
  );
  await harness.controller.run(
    ProcessingInput(
      source: NoteSource.recording,
      knownDurationSec: 481,
      audio: ManagedAudioFile(
        path: file.path,
        ownership: AudioOwnership.temporary,
      ),
      settings: settings,
      live: live,
    ),
    save: false,
  );
  final upload = harness.clientFactory.upload!;
  final size = await upload.validate();
  expect(size, rest.length + RecordingLimits.headerBytes);
  expect(await upload.openRead(size).expand((bytes) => bytes).toList(), [
    ...waveHeader(rest.length, 16000),
    ...rest,
  ]);
  const expected = '## Einkaufsliste\n\n- Tee\n- Brot\n- Milch.';
  expect(harness.clientFactory.summaryInput, expected);
  expect(harness.state.result!.fullTranscriptText, expected);
  expect(harness.clientFactory.calls, hasLength(2));
}
