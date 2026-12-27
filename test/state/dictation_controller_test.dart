import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:transcriber/data/catalog/dictation_mode.dart';
import 'package:transcriber/data/catalog/dictation_plan.dart';
import 'package:transcriber/data/database/app_database.dart';
import 'package:transcriber/data/models/app_settings.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/data/models/speech_preferences.dart';
import 'package:transcriber/data/models/transcription_language.dart';
import 'package:transcriber/data/repositories/dictation_cache.dart';
import 'package:transcriber/data/repositories/settings_repository.dart';
import 'package:transcriber/services/dictation/dictation_platform.dart';
import 'package:transcriber/services/dictation/live_transcription.dart';
import 'package:transcriber/services/dictation/live_transcription_client_factory.dart';
import 'package:transcriber/services/remote/provider_model_catalog.dart';
import 'package:transcriber/state/dictation_controller.dart';
import 'package:transcriber/state/dictation_state.dart';

import '../services/dictation/live_test_support.dart';
import 'dictation_test_support.dart';

part 'dictation_controller_gemini_cases.dart';
part 'dictation_discovery_cases.dart';
part 'dictation_negotiation_cases.dart';
part 'dictation_controller_pill_cases.dart';
part 'dictation_controller_session_cases.dart';
part 'dictation_controller_race_cases.dart';

late AppDatabase database;
late SettingsRepository repository;
late FakeDictationPlatform platform;
late List<FakeLiveTranscriptionClient> clients;
late List<LiveTranscriptionConfig> configurations;
late DictationController controller;
Completer<void>? connectionGate;

void main() {
  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    FlutterSecureStorage.setMockInitialValues({'api_key_openai': 'test-key'});
    repository = SettingsRepository(database);
    await repository.save(
      AppSettings.initial().copyWith(
        transcription: const TranscriptionSettings(
          provider: RemoteProviderId.openai,
          language: TranscriptionLanguage.de,
        ),
      ),
    );
    platform = FakeDictationPlatform();
    clients = [];
    connectionGate = null;
    configurations = [];
  });

  tearDown(() async {
    controller.dispose();
    for (final client in clients) {
      if (!client.controller.isClosed) await client.controller.close();
    }
    await platform.close();
    await database.close();
  });

  _registerDesktopPreviewTest();
  group('keyboard', () {
    setUp(() => _initializeController(pill: false));
    _registerStartupAndEditingTests();
    _registerSessionLifecycleTests();
    _registerSpeechConfigurationTest();
    _registerPauseTests();
    _registerSafetyTests();
    _registerSessionRaceTests();
  });
  group('discovery', _discoveryTests);
  group('Gemini Live', _registerGeminiTests);
  group('pill', () {
    setUp(() => _initializeController(pill: true));
    _registerPillTests();
    test(
      'a shortcut buffers the first pill frames before settings resolve',
      () async {
        controller.toggleFromShortcut('editor-1');
        expect(platform.starts.single.sampleRate, 24000);
        expect(clients, isEmpty);
        platform.emitAudio([1, 2, 3, 4]);
        await pumpEventQueue(times: 60);
        expect(clients.single.audio.single, [1, 2, 3, 4]);
        await controller.cancel();
      },
    );
    _registerSpeechConfigurationTest();
  });
}

Future<void> _initializeController({required bool pill}) async {
  controller = DictationController(
    settingsRepository: repository,
    platform: platform,
    pill: pill,
    clientFactory: (config) {
      configurations.add(config);
      final client = FakeLiveTranscriptionClient()
        ..connectionGate = connectionGate?.future;
      clients.add(client);
      return client;
    },
    reconnectDelays: const [Duration.zero, Duration.zero],
  );
  await controller.initialize();
}

void _registerStartupAndEditingTests() {
  test(
    'desktop captures before settings resolve and drops a cancelled start',
    () async {
      final opening = controller.start(
        captureProvider: RemoteProviderId.openai,
      );
      expect(platform.starts.single.sampleRate, 24000);
      platform.emitAudio([1, 2, 3, 4]);
      await controller.cancel();
      await opening;
      expect(clients.expand((client) => client.audio), isEmpty);
      expect(platform.commits, isEmpty);
    },
  );

  for (final surface in ['keyboard', 'desktop']) {
    test(
      'pause, resume and stop preserve the pending handshake ($surface)',
      () async {
        final gate = connectionGate = Completer<void>();
        final opening = controller.start(
          captureProvider: surface == 'desktop'
              ? RemoteProviderId.openai
              : null,
        );
        expect(platform.starts.single.sampleRate, 24000);
        platform.emitAudio([1, 2, 3, 4], level: 0.6);
        await pumpEventQueue(times: 60);
        expect(platform.starts, hasLength(1));
        final client = clients.single;
        await pumpEventQueue();
        expect(client.audio, isEmpty);
        await controller.togglePause();
        expect(controller.state.isPaused, isTrue);
        final resuming = controller.togglePause();
        await pumpEventQueue();
        expect(client.closed, isFalse);
        expect(clients.single, same(client));
        await resuming;
        expect(platform.resumeCount, 1);
        expect(client.audio, isEmpty);
        client.onFinish = const LiveTranscriptionFinal('First');
        final stopping = controller.stop();
        await pumpEventQueue();
        expect(client.audio, isEmpty);
        gate.complete();
        await opening;
        await stopping;
        expect(client.audio.single, [1, 2, 3, 4]);
        expect(platform.commits.single.text, 'First');
      },
    );
  }

  test(
    'streams audio and composes recognized text before committing',
    () async {
      await controller.start();
      platform.emitAudio([1, 2, 3], level: 0.7);
      clients.single.controller.add(const LiveTranscriptionPartial('Hal'));
      await pumpEventQueue();

      expect(clients.single.audio.single, [1, 2, 3]);
      expect(controller.state.phase, DictationPhase.correcting);
      expect(platform.compositions.single.text, 'Hal');

      clients.single.controller.add(const LiveTranscriptionFinal('Hallo'));
      await pumpEventQueue();
      expect(platform.compositions.last.text, 'Hallo');
      expect(platform.commits, isEmpty);
      expect(controller.state.phase, DictationPhase.recording);
      expect(controller.state.preview, 'Hallo');
    },
  );
}

void _registerPauseTests() {
  test(
    'a full reconnect buffer pauses capture and preserves the prefix',
    () async {
      await controller.start();
      clients.single.controller.add(const LiveTranscriptionDisconnected());
      final bytesPerFrame = platform.starts.single.sampleRate * 2 ~/ 25;
      for (var i = 0; i < 32; i++) {
        platform.emitAudio(Uint8List(bytesPerFrame)..first = i);
      }
      await pumpEventQueue();
      expect(platform.pauseCount, 1);
      expect(controller.state.phase, DictationPhase.paused);
      expect(controller.state.errorCode, 'audio_gap');
      expect(
        clients.last.audio.map((chunk) => chunk.first),
        List.generate(30, (i) => i),
      );
      await controller.togglePause();
      expect(controller.state.errorCode, isNull);
      expect(platform.resumeCount, 1);
    },
  );

  test('pauses capture and resumes the same live session', () async {
    await controller.start();
    platform.emitAudio([1, 2], level: 0.6);
    await pumpEventQueue();

    await controller.togglePause();
    platform.emitAudio([3, 4], level: 0.9);
    clients.single.controller.add(
      const LiveTranscriptionPartial('Zwischenstand'),
    );
    await pumpEventQueue();

    expect(controller.state.phase, DictationPhase.paused);
    expect(controller.state.preview, 'Zwischenstand');
    expect(platform.pauseCount, 1);
    expect(clients.single.audio, [
      [1, 2],
    ]);
    expect(clients.single.closed, isFalse);

    await controller.togglePause();

    expect(controller.state.phase, DictationPhase.recording);
    expect(platform.resumeCount, 1);
    expect(clients, hasLength(1));
    expect(platform.screenRequests, [('editor-1', true)]);
    await controller.cancel();
    expect(platform.screenRequests.last, ('editor-1', false));

    await repository.saveSpeechPreferences(
      const SpeechPreferences().copyWith(keepScreenOn: false),
    );
    await controller.start();
    expect(controller.state.isLive, isTrue);
    await controller.cancel();
    expect(platform.screenRequests, hasLength(2));
  });
}

void _registerSafetyTests() {
  test('denied permission blocks capture and missing credentials discard local audio', () async {
    platform.changeEditor(
      const KeyboardEditorState(
        sessionId: 'editor-2',
        visible: true,
        supported: true,
        microphoneGranted: false,
      ),
    );
    await pumpEventQueue();
    await controller.start();
    expect(controller.state.errorCode, 'microphone_denied');
    expect(platform.starts, isEmpty);

    platform.changeEditor(
      const KeyboardEditorState(
        sessionId: 'editor-3',
        visible: true,
        supported: true,
        microphoneGranted: true,
      ),
    );
    FlutterSecureStorage.setMockInitialValues({});
    await pumpEventQueue();
    await controller.start();
    expect(controller.state.errorCode, 'api_key_missing');
    expect(platform.starts.single.sessionId, 'editor-3');
    expect(platform.stops, contains('editor-3'));
    expect(clients, isEmpty);
    expect(platform.commits, isEmpty);
  });
}
