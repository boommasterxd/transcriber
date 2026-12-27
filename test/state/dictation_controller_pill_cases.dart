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

    test('a revoked recorder cannot insert a concurrent final', _revokedStop);

    test(
      'previews every turn but inserts the complete text only once on stop',
      () async {
        final client = clients.single;
        client.controller.add(const LiveTranscriptionPartial('Hel'));
        await pumpEventQueue();
        expect(platform.commits, isEmpty);
        expect(platform.compositions, isEmpty);
        expect(controller.state.preview, 'Hel');
        client.controller.add(
          const LiveTranscriptionPartial('Hel', following: 'world'),
        );
        expect(controller.state.preview, 'Hel world');

        client.controller.add(const LiveTranscriptionFinal('Hello'));
        await pumpEventQueue();
        expect(platform.commits, isEmpty);
        client.controller.add(const LiveTranscriptionFinal(','));
        client.controller.add(const LiveTranscriptionFinal('world'));
        client.controller.add(const LiveTranscriptionPartial('draft'));
        expect(controller.state.preview, 'Hello, world draft');
        expect(platform.commits, isEmpty);
        client.onFinish = const LiveTranscriptionFinal('!');
        await Future.wait([controller.stop(), controller.stop()]);
        expect(platform.commits.single.text, 'Hello, world!');
        expect(controller.state.preview, isEmpty);
        expect(platform.compositions, isEmpty);
        expect(controller.state.phase, DictationPhase.ready);
      },
    );

    test(
      'cancel drops the whole preview and never writes to the editor',
      () async {
        final old = clients.single.controller;
        old.add(const LiveTranscriptionFinal('First'));
        await pumpEventQueue();
        old.add(const LiveTranscriptionPartial('not confirmed'));
        await controller.cancel();
        expect(platform.clears, isEmpty);
        expect(controller.state.preview, isEmpty);
        expect(platform.commits, isEmpty);
        await controller.start();
        old.add(const LiveTranscriptionFinal('late'));
        clients.last.controller.add(const LiveTranscriptionFinal('Next'));
        clients.last.controller.add(const LiveTranscriptionPartial('draft'));
        await controller.stop();
        expect(platform.commits.single.text, 'Next draft');
        expect(platform.recovering, isTrue);
        expect(platform.compositions, isEmpty);
      },
    );

    test(
      'a field change during stop never inserts into either field',
      () async {
        final gate = platform.stopGate = Completer<bool>();
        clients.single.controller.add(const LiveTranscriptionFinal('First'));
        clients.single.controller.add(const LiveTranscriptionFinal('Second'));
        final stopped = controller.stop();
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
        await stopped;
        await pumpEventQueue();
        expect(platform.commits, isEmpty);
        expect(platform.clears, isEmpty);
        expect(controller.state.preview, isEmpty);
        expect(controller.state.phase, DictationPhase.ready);
      },
    );
  });
}

Future<void> _revokedStop() async {
  final stop = platform.stopGate = Completer<bool>();
  clients.single.onFinish = const LiveTranscriptionFinal('Last word');
  final stopping = controller.stop();
  await pumpEventQueue();
  expect(controller.state.preview, 'Last word');
  expect(platform.commits, isEmpty);
  stop.complete(false);
  await stopping;
  expect(platform.commits, isEmpty);
  expect(controller.state.preview, isEmpty);
  expect(controller.state.phase, DictationPhase.ready);
}
