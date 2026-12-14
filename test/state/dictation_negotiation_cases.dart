part of 'dictation_controller_test.dart';

const _rejected = {
  'type': 'error',
  'error': {
    'code': 'unsupported_model',
    'param': 'session.audio.input.transcription.model',
  },
};

void _registerNegotiationTests() {
  test('low delay rejection does not blacklist the live model', _optionalDelay);
  test('competing controllers cannot probe the same provider', _parallelSetup);
  _setupFailures();

  test(
    'key replacement while negotiating revokes the delayed session',
    () async {
      final sockets = await _prepareRoutes(_open, (_) => null);
      final start = controller.start();
      await pumpEventQueue();
      await repository.setApiKey(_open, 'rotated-fixture');
      sockets.single.controller.add(jsonEncode(_ack(_futureLive)));
      await start;
      expect(platform.starts, isEmpty);
      expect((await repository.dictationCache.read(_open)).results, isEmpty);
      expect(sockets.single.closed, isTrue);
    },
  );

  test('a broken setup cannot silently downgrade the next attempt', () async {
    final sockets = await _prepareRoutes(_open, (_) => null);
    final start = controller.start();
    await pumpEventQueue();
    await sockets.single.controller.close();
    await start;
    expect(platform.starts, isEmpty);
    expect((await repository.dictationCache.read(_open)).results, isEmpty);
    expect(controller.state.phase, DictationPhase.error);
    expect(configurations, hasLength(1));
  });

  test(
    'a rejected sibling falls back to original manual turns, never replays',
    _manualFallback,
  );
  test(
    'an explicit refusal of both routes delays transfer until stop',
    _bufferFallback,
  );
  test(
    'unsupported SMART keeps the same model and tries VERBATIM',
    _smartFallback,
  );
  test(
    'cancellation and a delayed model change cannot start recording',
    _lateSetup,
  );
}

void _setupFailures() {
  test('conflicting setup acknowledgement never authorizes capture', () async {
    await _prepareRoutes(_open, (_) => _ack('gpt-something-else'));
    await controller.start();
    expect(controller.state.phase, DictationPhase.error);
    expect(platform.starts, isEmpty);
    expect((await repository.dictationCache.read(_open)).results, isEmpty);
  });
  for (final code in [
    'invalid_api_key',
    'insufficient_quota',
    'rate_limit_exceeded',
    'model_not_found',
    'server_error',
  ]) {
    test('$code is not evidence against streaming', () async {
      final sockets = await _prepareRoutes(
        _open,
        (_) => {
          'type': 'error',
          'error': {
            'code': code,
            'message': 'Unsupported model for this account',
          },
        },
      );
      await controller.start();
      expect(platform.starts, isEmpty);
      expect(controller.state.phase, DictationPhase.error);
      expect(sockets, hasLength(1));
      expect((await repository.dictationCache.read(_open)).results, isEmpty);
    });
  }
}

Future<void> _optionalDelay() async {
  var attempts = 0;
  final sockets = await _prepareRoutes(_open, (id) {
    if (attempts++ > 0) return _ack(id);
    return {
      'type': 'error',
      'error': {
        'code': 'unsupported_parameter',
        'param': 'session.audio.input.transcription.delay',
        'message': 'Unsupported parameter: transcription.delay',
      },
    };
  });
  await controller.start();
  expect(sockets, hasLength(2));
  expect(sockets.first.sent.single, contains('"delay"'));
  expect(sockets.last.sent.single, isNot(contains('"delay"')));
  await controller.cancel();
  await controller.start();
  expect(sockets, hasLength(3));
  expect(sockets.last.sent.single, isNot(contains('"delay"')));
  expect(configurations.every((c) => c.modelId == _futureLive), isTrue);
  await controller.cancel();
}

Future<void> _parallelSetup() async {
  final sockets = await _prepareRoutes(_open, (_) => null);
  final starting = controller.start();
  await pumpEventQueue();
  final other = DictationController(
    settingsRepository: repository,
    platform: platform,
    clientFactory: (_) {
      clients.add(FakeLiveTranscriptionClient());
      return clients.last;
    },
  );
  addTearDown(other.dispose);
  await other.initialize();
  await other.start();
  expect(clients, isEmpty);
  expect(platform.starts, isEmpty);
  sockets.single.controller.add(jsonEncode(_ack(_futureLive)));
  await starting;
  expect(platform.starts, hasLength(1));
  await controller.cancel();
}

Future<void> _manualFallback() async {
  final sockets = await _prepareRoutes(
    _open,
    (id) => id == _futureLive ? _rejected : _ack(id),
  );
  await controller.start();
  expect(configurations.map((c) => c.modelId), [_futureLive, _futureFile]);
  expect(controller.state.mode, DictationMode.streaming);
  expect(platform.starts.single.sampleRate, 24000);
  platform.emitAudio([1, 0]);
  await pumpEventQueue();
  expect(sockets.first.sent, hasLength(1));
  final socket = sockets.last;
  expect(socket.sent.where((s) => s.contains('buffer.append')), hasLength(1));
  final draft = jsonEncode({
    'type': 'conversation.item.input_audio_transcription.delta',
    'event_id': 'a',
    'item_id': 'first',
    'delta': 'Dienstag',
  });
  socket.controller
    ..add(draft)
    ..add(draft);
  await pumpEventQueue();
  expect(platform.compositions.single.text, 'Dienstag');
  final stop = controller.stop();
  await pumpEventQueue();
  socket.controller.add(
    '{"type":"input_audio_buffer.committed","item_id":"first"}',
  );
  const done =
      '{"type":"conversation.item.input_audio_transcription.completed","item_id":"first","transcript":"Mittwoch."}';
  socket.controller
    ..add(done)
    ..add(done)
    ..add(draft);
  await stop;
  expect(platform.commits.single.text, 'Mittwoch.');
  await controller.start();
  expect(sockets, hasLength(3));
  expect(configurations.last.modelId, _futureFile);
  await controller.cancel();
}

Future<void> _bufferFallback() async {
  final sockets = await _prepareRoutes(_open, (_) => _rejected);
  await controller.start();
  expect(controller.state.mode, DictationMode.afterStop);
  expect(platform.starts.single.sampleRate, 16000);
  platform.emitAudio([1, 0]);
  await pumpEventQueue();
  await controller.cancel();
  await controller.start();
  expect(sockets, hasLength(2));
  expect(sockets.every((s) => s.sent.length == 1), isTrue);
  expect(configurations.last.fileId, _futureFile);
  await controller.cancel();
  expect(platform.commits, isEmpty);
}

Future<void> _smartFallback() async {
  var first = true;
  final sockets = await _prepareRoutes(_google, (_) {
    if (!first) return {'setupComplete': {}};
    first = false;
    return {
      'error': {
        'status': 'INVALID_ARGUMENT',
        'code': 400,
        'message': 'SMART mode not supported',
      },
    };
  });
  await controller.start();
  expect(sockets.first.sent.single, contains('SMART'));
  expect(sockets.last.sent.single, contains('VERBATIM'));
  expect(configurations.every((c) => c.modelId == _googleAlias), isTrue);
  expect(platform.starts, hasLength(1));
  await controller.cancel();
  await controller.start();
  expect(sockets, hasLength(3));
  expect(sockets.last.sent.single, contains('VERBATIM'));
  await controller.cancel();
}

Future<void> _lateSetup() async {
  final sockets = await _prepareRoutes(_open, (_) => null);
  final checking = controller.start();
  await pumpEventQueue();
  await controller.start();
  expect(sockets, hasLength(1));
  await controller.cancel();
  await checking;
  expect(sockets.single.closed, isTrue);
  final second = controller.start();
  await pumpEventQueue();
  await repository.save(AppSettings.initial());
  sockets.last.controller.add(jsonEncode(_ack(_futureLive)));
  await second;
  expect(platform.starts, isEmpty);
  expect(platform.commits, isEmpty);
}
