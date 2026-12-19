part of 'dictation_controller_test.dart';

void _registerPillTests() {
  test(
    'buffered pill uploads once on stop and never at discard',
    () => _verifyBufferedSession(pill: true),
  );

  group('live pill', () {
    setUp(() async {
      await controller.start();
      expect(configurations.single.mode.streamsAudio, isTrue);
    });

    test('a revoked recorder cannot append a concurrent final', () async {
      final stop = platform.stopGate = Completer<bool>();
      clients.single.onFinish = const LiveTranscriptionFinal('Last word');
      final stopping = controller.stop();
      await pumpEventQueue();
      expect(platform.commits, isEmpty);
      stop.complete(false);
      await stopping;
      expect(platform.commits, isEmpty);
      expect(controller.state.phase, DictationPhase.ready);
    });

    test(
      'only inserts confirmed suffixes and drains the tail exactly once',
      () async {
        final client = clients.single;
        client.controller.add(const LiveTranscriptionPartial('Hel'));
        await pumpEventQueue();
        expect(platform.commits, isEmpty);
        expect(platform.compositions, isEmpty);

        client.controller.add(const LiveTranscriptionFinal('Hello'));
        await pumpEventQueue();
        expect(platform.commits.single.text, 'Hello');
        client.controller.add(const LiveTranscriptionFinal(','));
        client.controller.add(const LiveTranscriptionFinal('world'));
        client.controller.add(const LiveTranscriptionPartial('draft'));
        client.onFinish = const LiveTranscriptionFinal('!');
        await Future.wait([controller.stop(), controller.stop()]);
        expect(
          platform.commits.map((item) => item.text).join(),
          'Hello, world!',
        );
        expect(platform.compositions, isEmpty);
        expect(controller.state.phase, DictationPhase.ready);
      },
    );

    test(
      'cancel leaves inserted words and drops drafts and delayed results',
      () async {
        final old = clients.single.controller;
        old.add(const LiveTranscriptionFinal('First'));
        await pumpEventQueue();
        old.add(const LiveTranscriptionPartial('not confirmed'));
        await controller.cancel();
        expect(platform.clears, isEmpty);
        await controller.start();
        old.add(const LiveTranscriptionFinal('late'));
        clients.last.controller.add(const LiveTranscriptionFinal('Next'));
        clients.last.controller.add(const LiveTranscriptionPartial('draft'));
        await controller.stop();
        expect(platform.commits.map((item) => item.text), ['First', 'Next']);
        expect(platform.compositions, isEmpty);
      },
    );

    test(
      'a field change invalidates queued writes behind a slow insert',
      () async {
        final gate = platform.commitGate = Completer<bool>();
        clients.single.controller.add(const LiveTranscriptionFinal('First'));
        clients.single.controller.add(const LiveTranscriptionFinal('Second'));
        platform.changeEditor(
          const KeyboardEditorState(
            sessionId: 'other',
            visible: true,
            supported: true,
            microphoneGranted: true,
          ),
        );
        await pumpEventQueue();
        gate.complete(true);
        await pumpEventQueue();
        expect(platform.commits.single, (sessionId: 'editor-1', text: 'First'));
        expect(controller.state.phase, DictationPhase.ready);
      },
    );
  });
}
