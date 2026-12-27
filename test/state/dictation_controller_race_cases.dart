part of 'dictation_controller_test.dart';

Future<void> _checkColdKeyboard() async {
  final settings = _GatedSettingsRepository(database);
  final gate = settings.keyGate = Completer<String?>();
  final initial = await settings.load();
  controller.dispose();
  controller = _newController(settings);
  late Future<void> start;
  void startWhenReady() {
    if (controller.state.phase != DictationPhase.ready) return;
    controller.removeListener(startWhenReady);
    start = controller.start();
    expect(platform.starts.single.sampleRate, 24000);
    platform.emitAudio([1, 2, 3, 4]);
  }

  controller.addListener(startWhenReady);
  await controller.initialize(initialSettings: initial);
  await pumpEventQueue();
  expect(settings.keyReads, 1);
  expect(clients, isEmpty);
  gate.complete('synthetic-key');
  await start;
  expect(clients.single.audio.single, [1, 2, 3, 4]);
  await controller.cancel();
}

void _registerSessionRaceTests() {
  test(
    'a cold keyboard keeps the first frames until the key is checked',
    _checkColdKeyboard,
  );

  test(
    'a rejected stop blocks recovery of a concurrent failed stream',
    () async {
      await controller.start();
      final client = clients.single;
      client.controller.add(const LiveTranscriptionPartial('Draft'));
      await pumpEventQueue();
      final stop = platform.stopGate = Completer<bool>();
      client.onFinish = const LiveTranscriptionFailure('connection_failed');
      final stopping = controller.stop();
      await pumpEventQueue();
      expect(platform.commits, isEmpty);
      stop.complete(false);
      await stopping;
      await pumpEventQueue();
      expect(platform.commits, isEmpty);
      expect(platform.clears, ['editor-1']);
    },
  );

  test('stop drains only frames queued during a reconnect', () async {
    await _replaceController(repository);
    await controller.start();
    platform.emitAudio([1, 0]);
    await pumpEventQueue();
    final initial = clients.single;
    initial.controller.add(const LiveTranscriptionFinal('First.'));
    initial.controller.add(const LiveTranscriptionDisconnected());
    platform.emitAudio([2, 0]);
    await pumpEventQueue();
    expect(controller.state.phase, DictationPhase.reconnecting);
    await controller.stop();
    expect(clients, hasLength(2));
    expect(initial.audio.single.first, 1);
    expect(clients.last.audio.single.first, 2);
    expect(platform.commits.single.text, 'First.');
    expect(platform.recovering, isFalse);
  });

  test(
    'a terminal transport failure preserves the current draft once',
    () async {
      await controller.start();
      final stream = clients.single.controller;
      stream.add(const LiveTranscriptionPartial('Recognized'));
      await pumpEventQueue();
      stream.add(const LiveTranscriptionFailure('connection_failed'));
      await pumpEventQueue();
      expect(platform.commits.single.text, 'Recognized');
      expect(platform.recovering, isTrue);
      expect(controller.state.phase, DictationPhase.error);
      expect(platform.clears, isEmpty);
    },
  );

  _registerFinalizationTests();
  _registerEditorChangeTest();
}

void _registerFinalizationTests() {
  for (final paused in [true, false]) {
    test('a disconnect before a final result preserves the selection '
        '(paused=$paused)', () async {
      await controller.start();
      final client = clients.single;
      client.controller.add(const LiveTranscriptionPartial('Draft'));
      await pumpEventQueue();
      if (paused) {
        await controller.togglePause();
        client.controller.add(const LiveTranscriptionDisconnected());
        await pumpEventQueue();
      } else {
        client.onFinish = const LiveTranscriptionDisconnected();
      }
      await controller.stop();
      expect(platform.commits.single.text, 'Draft');
      expect(platform.recovering, isTrue);
    });
  }

  test(
    'a failed finalization at the time limit only recovers a draft',
    () async {
      late void Function() expire;
      await runZoned(
        controller.start,
        zoneSpecification: ZoneSpecification(
          createTimer: (_, parent, zone, duration, callback) {
            if (duration == LiveTranscriptionLimits.maximumSessionDuration) {
              expire = callback;
            }
            return parent.createTimer(zone, duration, callback);
          },
        ),
      );
      final client = clients.single;
      client.controller.add(const LiveTranscriptionPartial('Draft'));
      client.onFinish = const LiveTranscriptionFailure('connection_failed');
      expire();
      await pumpEventQueue();
      expect(platform.commits.single.text, 'Draft');
      expect(platform.recovering, isTrue);
      await controller.start();
      clients.last.controller.add(const LiveTranscriptionFinal('Next'));
      await controller.stop();
      expect(platform.commits.last.text, 'Next');
      expect(platform.recovering, isFalse);
    },
  );

  test('blank recognition cannot replace an existing selection', () async {
    await controller.start();
    clients.single.controller.add(const LiveTranscriptionPartial('  \n '));
    await controller.stop();
    expect(platform.commits, isEmpty);
  });
}

void _registerEditorChangeTest() {
  test(
    'rejects a credential read completing after editor replacement',
    () async {
      final settings = _GatedSettingsRepository(database);
      await _replaceController(settings);
      final gate = Completer<String?>();
      settings.keyGate = gate;
      final starting = controller.start();
      await pumpEventQueue();
      expect(settings.keyReads, 1);
      expect(platform.starts.single.sessionId, 'editor-1');
      platform.emitAudio([1, 2, 3, 4]);
      await pumpEventQueue();

      platform.changeEditor(
        const KeyboardEditorState(
          sessionId: 'editor-2',
          visible: true,
          supported: true,
          microphoneGranted: true,
        ),
      );
      await pumpEventQueue();
      gate.complete('synthetic-key');
      await starting;

      expect(clients, isEmpty);
      expect(platform.stops, contains('editor-1'));
      expect(platform.commits, isEmpty);
      expect(controller.state.phase, DictationPhase.ready);
    },
  );
}

Future<void> _replaceController(SettingsRepository settings) async {
  controller.dispose();
  controller = _newController(settings);
  await controller.initialize();
}

DictationController _newController(SettingsRepository settings) =>
    DictationController(
      settingsRepository: settings,
      platform: platform,
      clientFactory: (_) {
        final client = FakeLiveTranscriptionClient();
        clients.add(client);
        return client;
      },
    );

final class _GatedSettingsRepository extends SettingsRepository {
  _GatedSettingsRepository(super.database);

  int keyReads = 0;
  Completer<String?>? keyGate;

  @override
  Future<String?> apiKey(RemoteProviderId provider) async {
    keyReads++;
    final gate = keyGate;
    return gate == null ? 'synthetic-key' : gate.future;
  }
}
