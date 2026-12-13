part of 'processing_controller_test.dart';

void _registerNoteSummaryTests() {
  test(
    'manual summary sends only text once and preserves the recording',
    () async {
      final h = await _manualHarness();
      final note = (await h.notesRepository.load()).single;
      h.settingsRepository.speech = _fastSummary();
      final action = h.manualAction(note);
      expect(h.clientFactory.calls, [(RemoteProviderId.openai, 'asr-key')]);
      h.clientFactory.summaryResponse =
          '{"title":"New","gist":"Gist","points":["Fact"],"todos":["Task"]}';
      await Future.wait([action(), action()]);
      final updated = (await h.notesRepository.load()).single;
      expect(updated.title, note.title);
      expect(updated.audioPath, note.audioPath);
      expect(updated.fullTranscriptText, note.fullTranscriptText);
      expect(updated.hasAiGeneratedSummary, isTrue);
      expect(updated.gist, 'Gist');
      expect(updated.points, ['Fact']);
      expect(updated.todos.single.text, 'Task');
      expect(updated.llmSub, h.target.providerName);
      expect(h.clientFactory.requestedSpeed, ProcessingSpeed.fast);
      expect(h.clientFactory.summaryInput, contains(note.fullTranscriptText));
      expect(
        h.container.read(settingsControllerProvider).summarizeEnabled,
        isFalse,
      );
      await h.manualAction(updated)();
      expect(h.clientFactory.calls, [
        (RemoteProviderId.openai, 'asr-key'),
        (RemoteProviderId.google, 'summary-key'),
      ]);
    },
  );

  test('manual summary in a share preview is staged until Save', () async {
    final h = await _manualHarness(save: false);
    await h.manualAction(h.state.result!, preview: true)();
    expect(h.state.result!.gist, 'Gist');
    expect(await h.notesRepository.load(), isEmpty);
    await h.controller.commit();
    expect((await h.notesRepository.load()).single.gist, 'Gist');
  });

  test(
    'failed summary keeps the transcript and allows explicit retry',
    () async {
      final h = await _manualHarness();
      final note = (await h.notesRepository.load()).single;
      final action = h.manualAction(note);
      h.clientFactory.summaryError = StateError('offline');
      await action();
      expect(
        h.container.read(noteSummaryProvider(note.id)),
        SummaryPhase.failed,
      );
      final stored = (await h.notesRepository.load()).single;
      expect(stored.hasOverview, isFalse);
      expect(stored.fullTranscriptText, note.fullTranscriptText);
      h.clientFactory.summaryError = null;
      await action();
      expect((await h.notesRepository.load()).single.hasOverview, isTrue);
    },
  );

  _registerSummaryGuardTests();

  for (final remove in [false, true]) {
    test(
      'late reply after ${remove ? "deletion" : "cancellation"} is ignored',
      () async {
        final h = await _manualHarness();
        final note = (await h.notesRepository.load()).single;
        final started = Completer<void>();
        final gate = Completer<void>();
        h.clientFactory.beforeStage = (step, cancellation) async {
          started.complete();
          await gate.future;
        };
        final action = h.manualAction(note)();
        await started.future;
        if (remove) {
          await h.notesRepository.remove(note.id);
        } else {
          h.container.read(noteSummaryProvider(note.id).notifier).cancel();
        }
        gate.complete();
        await action;
        final notes = await h.notesRepository.load();
        if (remove) {
          expect(notes, isEmpty);
        } else {
          expect(notes.single.hasOverview, isFalse);
        }
      },
    );
  }
}

Future<_Harness> _manualHarness({bool save = true}) async {
  final h = await _Harness.create(summaryEnabled: false);
  addTearDown(h.dispose);
  await h.run(save: save);
  return h;
}

extension on _Harness {
  StageInfo get target =>
      ProcessingProfile.resolve(container.read(settingsControllerProvider))
          .summary;

  Future<void> Function() manualAction(
    TranscriptNote note, {
    bool preview = false,
  }) {
    final provider = noteSummaryProvider(note.id);
    container.listen(provider, (_, _) {});
    return () =>
        container.read(provider.notifier).start(note, target, preview: preview);
  }
}

void _registerSummaryGuardTests() {
  test('changed target or missing key never sends a transcript', () async {
    final h = await _manualHarness();
    final note = (await h.notesRepository.load()).single;
    final action = h.manualAction(note);
    final provider = noteSummaryProvider(note.id);
    final stale = StageInfo(
      name: 'previous-model',
      provider: h.target.provider,
    );
    await h.container
        .read(provider.notifier)
        .start(note, stale, preview: false);
    expect(h.container.read(provider), SummaryPhase.changed);
    h.settingsRepository.keys.clear();
    await action();
    expect(h.container.read(provider), SummaryPhase.missingKey);
    expect(h.clientFactory.calls, hasLength(1));
    expect(h.clientFactory.summaryInput, isNull);
  });

  test(
    'failed local write rolls back all fields and retries without API cost',
    () async {
      final h = await _manualHarness();
      final note = (await h.notesRepository.load()).single;
      final action = h.manualAction(note);
      h.clientFactory.summaryResponse =
          '{"gist":"Gist","points":["Fact"],"todos":["Task"]}';
      await h.database.customStatement(
        "CREATE TEMP TRIGGER fail_summary BEFORE INSERT ON note_todos "
        "BEGIN SELECT RAISE(ABORT, 'fixture failure'); END",
      );
      await action();
      expect(
        h.container.read(noteSummaryProvider(note.id)),
        SummaryPhase.saveFailed,
      );
      expect((await h.notesRepository.load()).single.hasOverview, isFalse);
      await h.database.customStatement('DROP TRIGGER fail_summary');
      await action();
      final result = (await h.notesRepository.load()).single;
      expect(result.gist, 'Gist');
      expect(result.points, ['Fact']);
      expect(result.todos.single.text, 'Task');
      expect(h.clientFactory.calls, hasLength(2));
    },
  );
}
