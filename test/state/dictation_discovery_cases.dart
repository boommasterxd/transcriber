part of 'dictation_controller_test.dart';

const _futureFile = 'gpt-transcribe-2099-12-01';
const _futureLive = 'gpt-live-transcribe-2099-12-01';
const _googleFile = 'gemini-transcribe-next';
const _googleAlias = 'gemini-speech-preview-009';
const _open = RemoteProviderId.openai;
const _google = RemoteProviderId.google;

void _discoveryTests() {
  test('a cold keyboard reuses a verified model after a month', _coldListing);
  test('rate limiting preserves prior live support', _verifiedTransportError);
  test(
    'a versioned alias gets a neutral check and only real observations count',
    _aliasEvidence,
  );
  _registerNegotiationTests();
}

class _TimedSettings extends SettingsRepository {
  _TimedSettings(super.database);

  DateTime now = DateTime.utc(2026, 1, 1);
  late final _cache = DictationCache(
    const FlutterSecureStorage(),
    clock: () => now,
  );

  @override
  DictationCache get dictationCache => _cache;
}

Future<void> _coldListing() async {
  final settings = _TimedSettings(database);
  repository = settings;
  final sockets = await _prepareRoutes(_open, _ack);
  await repository.setApiKey(_open, 'synthetic-new');
  await repository.saveSpeechPreferences(
    const SpeechPreferences(words: ['Fjordheim']),
  );
  var calls = 0;
  final catalog = MockClient((request) async {
    calls++;
    expect(request.method, 'GET');
    expect(request.url.path, '/v1/models');
    expect(request.body, isEmpty);
    expect(platform.starts, isEmpty);
    return http.Response(
      jsonEncode({
        'data': [
          {'id': _futureFile, 'created': 81},
          {'id': _futureLive, 'created': 84},
        ],
      }),
      200,
    );
  });
  await http.runWithClient(() async {
    await controller.start();
    expect(controller.state.modelId, _futureLive);
    expect(controller.state.phase, DictationPhase.recording);
    await controller.cancel();
    settings.now = settings.now.add(const Duration(days: 30));
    await controller.start();
    expect(controller.state.phase, DictationPhase.recording);
    await controller.cancel();
  }, () => catalog);
  expect(calls, 1);
  expect(sockets, hasLength(3));
  expect(configurations.map((c) => c.inspectSetup), [true, false, false]);
}

Future<void> _verifiedTransportError() async {
  var limited = false;
  final sockets = await _prepareRoutes(_open, (id) {
    if (!limited) return _ack(id);
    return {
      'type': 'error',
      'error': {'code': 'rate_limit_exceeded'},
    };
  });
  await controller.start();
  await controller.cancel();
  limited = true;
  await controller.start();
  expect(controller.state.phase, DictationPhase.error);
  expect(platform.starts, hasLength(2));
  expect(platform.stops, hasLength(2));
  expect(
    sockets.last.sent.any((s) => s.contains('input_audio_buffer.append')),
    isFalse,
  );
  limited = false;
  await controller.start();
  expect(controller.state.phase, DictationPhase.recording);
  expect(sockets, hasLength(3));
  expect(configurations.map((c) => c.inspectSetup), [true, false, false]);
  expect(configurations.every((c) => c.modelId == _futureLive), isTrue);
  await controller.cancel();
}

Future<void> _aliasEvidence() async {
  final settings = _TimedSettings(database);
  repository = settings;
  final sockets = await _prepareRoutes(_google, (_) => {'setupComplete': {}});
  await repository.saveSpeechPreferences(
    const SpeechPreferences(words: ['Fjordheim']),
  );
  await controller.start();
  expect(controller.state.phase, DictationPhase.recording);
  expect(controller.state.mode, DictationMode.streaming);
  expect(sockets, hasLength(2));
  expect(sockets.first.sent.single, contains(_googleAlias));
  expect(sockets.first.sent.single, isNot(contains('Fjordheim')));
  expect(sockets.first.closed, isTrue);
  expect(sockets.last.sent.single, contains('Fjordheim'));
  expect(platform.starts.single.sampleRate, 16000);
  final cache = repository.dictationCache;
  final initial = await cache.read(_google);
  expect(initial.results.values.single.keys, [DictationFeature.stream]);
  sockets.last.controller.add(
    '{"serverContent":{"inputTranscription":{"text":"premature"}}}',
  );
  await pumpEventQueue();
  expect(platform.compositions, isEmpty);
  platform.emitAudio([1, 0]);
  await pumpEventQueue();
  await _geminiText(sockets.last, 'Am Di', interim: true);
  await _geminiText(sockets.last, 'Am Dienstag.');
  await _geminiText(sockets.last, 'Am Mittwoch.');
  expect(platform.compositions.last.text, 'Am Mittwoch.');
  expect(controller.state.mode, DictationMode.live);
  final evidence = await cache.read(_google);
  expect(
    evidence.results.values.single.keys,
    containsAll([
      DictationFeature.stream,
      DictationFeature.partial,
      DictationFeature.continuous,
      DictationFeature.finalText,
      DictationFeature.correction,
    ]),
  );
  await controller.cancel();
  settings.now = settings.now.add(const Duration(days: 30));
  await repository.setApiKey(_google, 'synthetic');
  await http.runWithClient(
    controller.start,
    () => MockClient((_) async => fail('Unexpected Gemini catalog request')),
  );
  expect(sockets, hasLength(3));
  expect(sockets.last.sent.single, contains('Fjordheim'));
  expect(controller.state.mode, DictationMode.live);
  expect((await cache.read(_google)).results, evidence.results);
  expect((await repository.load()).asrModelId(_google), _googleFile);
  await controller.cancel();
  await repository.deleteApiKey(_google);
  final cleared = await cache.read(_google);
  expect(cleared.results, isEmpty);
  expect(cleared.hints, isEmpty);
}

Map<String, Object> _ack(String id) => {
  'type': 'session.updated',
  'session': {
    'type': 'transcription',
    'audio': {
      'input': {
        'turn_detection': null,
        'transcription': {'model': id},
      },
    },
  },
};

Future<List<FakeLiveSocket>> _prepareRoutes(
  RemoteProviderId provider,
  Object? Function(String) answer,
) async {
  final file = provider == _open ? _futureFile : _googleFile;
  final catalog = provider == _open
      ? ProviderModelCatalog.openAi([
          {'id': _futureFile, 'created': 47},
          {'id': _futureLive, 'created': 55},
        ])
      : await ProviderModelCatalog.loadGooglePages(
          Stream.fromIterable([
            [
              {
                'name': 'models/$_googleFile',
                'baseModelId': 'gemini-transcribe-9',
                'version': '009',
                'supportedGenerationMethods': ['generateContent'],
              },
            ],
            [
              {
                'name': 'models/$_googleAlias',
                'baseModelId': 'gemini-transcribe-live-9',
                'version': '009',
                'supportedGenerationMethods': ['bidiGenerateContent'],
              },
            ],
          ]),
        );
  await repository.save(
    AppSettings(
      transcription: TranscriptionSettings(
        provider: provider,
        models: {provider: file},
      ),
    ),
  );
  await repository.setApiKey(provider, 'synthetic');
  final cache = repository.dictationCache;
  await cache.catalog(
    provider,
    catalog.dictation,
    (await cache.read(provider)).epoch,
  );
  final sockets = <FakeLiveSocket>[];
  controller = DictationController(
    settingsRepository: repository,
    platform: platform,
    clientFactory: (config) {
      configurations.add(config);
      return createLiveTranscriptionClient(
        config,
        connector: (uri, headers, _) async {
          final socket = FakeLiveSocket();
          sockets.add(socket);
          socket.controller.onListen = () {
            final reply = answer(config.modelId);
            if (reply != null) socket.controller.add(jsonEncode(reply));
          };
          return socket;
        },
      );
    },
  );
  await controller.initialize();
  expect(controller.state.mode, DictationMode.pending);
  return sockets;
}
