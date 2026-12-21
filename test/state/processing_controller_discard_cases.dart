part of 'processing_controller_test.dart';

Future<void> _discardWhileSummarizing() async {
  final harness = await _Harness.create();
  addTearDown(harness.dispose);
  final gate = _pauseStage(harness, ProcessingStep.summarizing);
  final run = harness.run(save: true);
  try {
    await gate.started.future;
    expect(harness.container.read(sidebarPreviewProvider), isNotNull);
    await harness.controller.discardCurrent();
    expect(harness.container.read(sidebarPreviewProvider), isNull);
  } finally {
    gate.resume.complete();
    await run;
  }

  await _expectDiscardedRun(harness);
  final files = harness.root
      .list(recursive: true)
      .where((entry) => entry is File);
  expect(await files.isEmpty, isTrue);
}

void _registerRunningDiscardTests() {
  test(
    'discard during an automatic summary drains the private audio copy',
    _discardWhileSummarizing,
  );

  test('discard during transcription preserves external source', () async {
    final harness = await _Harness.create();
    addTearDown(harness.dispose);
    final gate = _pauseStage(harness, ProcessingStep.transcribing);

    final run = harness.run(save: false, ownership: AudioOwnership.external);
    await gate.started.future;
    await harness.controller.discardCurrent();
    gate.resume.complete();
    await run;

    await _expectDiscardedRun(harness, sourceRemains: true);
    expect(harness.clientFactory.calls, hasLength(1));
  });

  test('starts transcription while probing a shared file duration', () async {
    final metadata = _PendingAudioMetadata();
    final harness = await _Harness.create(
      summaryEnabled: false,
      metadata: metadata,
    );
    addTearDown(harness.dispose);
    final input = await harness.staging.rename(
      '${harness.staging.parent.path}/'
      '1770000000000_12345678-1234-1234-1234-123456789abc_Interview.m4a',
    );
    final stage = _pauseStage(harness, ProcessingStep.transcribing);

    final run = harness.controller.run(
      ProcessingInput(
        audio: ManagedAudioFile(
          path: input.path,
          ownership: AudioOwnership.temporary,
        ),
        source: NoteSource.shared,
      ),
      save: false,
    );
    try {
      await stage.started.future.timeout(const Duration(seconds: 5));
      expect(harness.container.read(sidebarPreviewProvider), isNull);
      expect(metadata.probedPath, input.path);
      expect(harness.state.fileName, 'Interview.m4a');
      expect(harness.state.result, isNull);
    } finally {
      stage.resume.complete();
      metadata.result.complete(const Duration(seconds: 23));
      await run;
    }

    final note = harness.state.result!;
    expect(note.durationSec, 23);
    expect(note.title, 'Interview.m4a');
    expect(await input.exists(), isTrue);
  });

  test('a late duration is retained without blocking the summary', () async {
    final metadata = _PendingAudioMetadata();
    final harness = await _Harness.create(metadata: metadata);
    addTearDown(harness.dispose);
    final stage = _pauseStage(harness, ProcessingStep.summarizing);
    final run = harness.run(save: true, knownDurationSec: null);
    try {
      await stage.started.future.timeout(const Duration(seconds: 5));
      expect(harness.state.preview?.fullTranscriptText, 'Transcript');
      expect(await harness.notesRepository.load(), isEmpty);
    } finally {
      stage.resume.complete();
      metadata.result.complete(const Duration(seconds: 37));
      await run;
    }
    final note = (await harness.notesRepository.load()).single;
    expect(note.durationSec, 37);
    expect(note.fullTranscriptText, 'Transcript');
    expect(note.hasOverview, isTrue);
  });
}

final class _PendingAudioMetadata extends AudioMetadata {
  final result = Completer<Duration?>();
  String? probedPath;

  @override
  Future<Duration?> duration(String path) {
    probedPath = path;
    return result.future;
  }
}

({Completer<void> started, Completer<void> resume}) _pauseStage(
  _Harness harness,
  ProcessingStep target,
) {
  final started = Completer<void>();
  final resume = Completer<void>();
  harness.clientFactory.beforeStage = (stage, _) async {
    if (stage != target) return;
    started.complete();
    await resume.future;
  };
  return (started: started, resume: resume);
}

Future<void> _expectDiscardedRun(
  _Harness harness, {
  bool sourceRemains = false,
}) async {
  expect(harness.state.running, isFalse);
  expect(harness.state.error, isNull);
  expect(harness.state.result, isNull);
  expect(await harness.notesRepository.load(), isEmpty);
  expect(await harness.staging.exists(), sourceRemains);
  final retained = Directory('${harness.root.path}/support/audio/retained');
  if (await retained.exists()) expect(await retained.list().toList(), isEmpty);
  await harness.controller.commit();
  expect(await harness.notesRepository.load(), isEmpty);
}
