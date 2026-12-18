part of 'processing_controller_test.dart';

void _registerSpeechPreferenceTests() {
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

  test(
    'a disconnected cleanup provider leaves the transcript intact',
    () async {
      final harness = await _Harness.create();
      addTearDown(harness.dispose);
      harness.settingsRepository.keys.remove(RemoteProviderId.google);
      harness.settingsRepository.speech = const SpeechPreferences(
        recordings: CleanupMode.advanced,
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
        recordings: CleanupMode.advanced,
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
