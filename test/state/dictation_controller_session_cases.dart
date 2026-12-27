part of 'dictation_controller_test.dart';

void _registerSpeechConfigurationTest() {
  test('reloads dictionary and uses only the approved cleanup key', () async {
    const speech = SpeechPreferences(
      cleanup: CleanupModes(dictation: CleanupMode.advanced),
      words: ['Lübeck'],
      editor: (provider: RemoteProviderId.google, modelId: 'gemini-3.8-flash'),
    );
    await repository.saveSpeechPreferences(speech);
    await controller.start();
    final first = configurations.single;
    expect(first.speech.dictation, CleanupMode.automatic);
    expect(first.speech.words, speech.words);
    expect(first.credentials.cleanup, isEmpty);
    await controller.stop();

    await repository.setApiKey(RemoteProviderId.google, 'synthetic-editor-key');
    await repository.saveSpeechPreferences(speech.copyWith(words: ['Kiel']));
    await controller.start();
    final next = configurations.last;
    expect(next.speech.dictation, CleanupMode.advanced);
    expect(next.speech.editor, speech.editor);
    expect(next.speech.words, ['Kiel']);
    expect(next.credentials.cleanup, 'synthetic-editor-key');
    expect(next.apiKey, 'test-key');
    expect(first.speech.words, ['Lübeck']);
    await controller.stop();
  });
}

void _registerSessionLifecycleTests() {
  _registerLiveModelSelectionTest();
  test(
    'buffered dictation only uploads at stop and writes the result once',
    () => _verifyBufferedSession(pill: false),
  );
  _registerManualPauseTest();
  _registerCompositionSessionChangeTest();
}

void _registerDesktopPreviewTest() {
  test('desktop previews late corrections before a single insertion', () async {
    await platform.close();
    platform = FakeDesktopPlatform();
    await _initializeController(pill: false);
    await controller.start();
    final client = clients.single;
    client.controller.add(
      const LiveTranscriptionPartial('One', following: 'Two'),
    );
    await pumpEventQueue();
    expect(platform.compositions.last.text, 'One Two');
    client.controller.add(const LiveTranscriptionFinal('First.'));
    client.controller.add(const LiveTranscriptionPartial('Two'));
    client.onFinish = const LiveTranscriptionFinal('Second.');
    final gate = platform.stopGate = Completer<bool>();
    final stopping = controller.stop();
    await pumpEventQueue();
    expect(platform.compositions.last.text, 'First. Second.');
    expect(platform.commits, isEmpty);
    gate.complete(true);
    await stopping;
    expect(platform.commits.single.text, 'First. Second.');
  });
}

void _registerLiveModelSelectionTest() {
  test('OpenAI uses its live counterpart only for default dictation', () async {
    final settings = await repository.load();
    expect(settings.asrModelId(RemoteProviderId.openai), 'gpt-transcribe');
    controller.updateIdleModel(settings);
    expect(controller.state.modelId, 'gpt-live-transcribe');
    await controller.start();
    expect(configurations.single.modelId, 'gpt-live-transcribe');
    await controller.stop();
    await repository.update(
      (s) => s.copyWith(
        transcription: s.transcription.copyWith(
          models: const {RemoteProviderId.openai: 'whisper-1'},
        ),
      ),
    );
    await controller.start();
    expect(configurations.last.modelId, 'whisper-1');
    await controller.stop();
  });

  test(
    'selects Gemini Live per session without changing file models',
    () async {
      await repository.setApiKey(
        RemoteProviderId.google,
        'synthetic-google-key',
      );
      final previous = await repository.update(
        (settings) => settings.copyWith(
          transcription: const TranscriptionSettings(
            provider: RemoteProviderId.google,
            models: {RemoteProviderId.google: 'gemini-3.5-transcribe'},
          ),
        ),
      );
      await controller.start();
      expect(configurations.single.modelId, 'gemini-3.5-transcribe-live');
      expect(controller.state.modelId, 'gemini-3.5-transcribe-live');

      final updated = await repository.update(
        (settings) => settings.copyWith(
          transcription: settings.transcription.copyWith(
            models: {RemoteProviderId.google: 'gemini-transcribe-1'},
          ),
        ),
      );
      controller.updateIdleModel(updated);
      expect(controller.state.modelId, 'gemini-3.5-transcribe-live');
      await controller.stop();

      await controller.start();
      expect(configurations.last.modelId, 'gemini-transcribe-live-1');
      expect(controller.state.modelId, 'gemini-transcribe-live-1');
      expect(
        (await repository.load()).asrModelId(RemoteProviderId.google),
        'gemini-transcribe-1',
      );
      expect(platform.starts.last.sampleRate, 16000);
      await controller.stop();

      await repository.save(previous);
      controller.updateIdleModel(await repository.load());
      await pumpEventQueue();
      expect(controller.state.modelId, 'gemini-3.5-transcribe-live');
    },
  );
}

void _registerManualPauseTest() {
  test('manual pause survives session expiry and a lost live socket', () async {
    final deadlines = <Timer>[];
    await runZoned(
      () async {
        await controller.start();
        clients.single.controller.add(
          const LiveTranscriptionFinal('Erster Satz.'),
        );
        clients.single.controller.add(const LiveTranscriptionPartial('Rest'));
        await pumpEventQueue();
        await controller.togglePause();
        expect(deadlines, isNotEmpty);
        expect(deadlines.where((timer) => timer.isActive), isEmpty);
        clients.single.controller.add(const LiveTranscriptionDisconnected());
        await pumpEventQueue();
        expect(controller.state.isPaused, isTrue);
        expect(clients.single.closed, isTrue);
        expect(platform.commits, isEmpty);
        await controller.togglePause();
        expect(deadlines.last.isActive, isTrue);
      },
      zoneSpecification: ZoneSpecification(
        createTimer: (self, parent, zone, duration, callback) {
          final timer = parent.createTimer(zone, duration, callback);
          if (duration >= LiveTranscriptionLimits.maximumIdleDuration) {
            deadlines.add(timer);
          }
          return timer;
        },
      ),
    );
    expect(clients, hasLength(2));
    expect(controller.state.phase, DictationPhase.recording);
    clients.last.controller.add(const LiveTranscriptionFinal('Weiter.'));
    await controller.stop();
    expect(platform.commits.single, (
      sessionId: 'editor-1',
      text: 'Erster Satz. Rest Weiter.',
    ));
    expect(platform.recovering, isFalse);
    expect(platform.clears, isEmpty);
  });
}

void _registerCompositionSessionChangeTest() {
  test('a rejected preview reports the field error without retrying', () async {
    platform.compositionGate = Completer<bool>()..complete(false);
    final stop = platform.stopGate = Completer<bool>();
    await controller.start();
    clients.single.controller.add(const LiveTranscriptionPartial('Test'));
    await pumpEventQueue();
    expect(controller.state.errorCode, 'editor_rejected');
    expect(platform.compositions, hasLength(1));
    expect(platform.commits, isEmpty);
    expect(controller.canStart, isFalse);
    await controller.start();
    stop.complete(true);
    await pumpEventQueue();
    expect(platform.starts, hasLength(1));
    expect(controller.canStart, isTrue);
    await controller.start();
    expect(platform.starts.last.sessionId, 'editor-1');
    expect(controller.state.phase, DictationPhase.recording);
    await controller.cancel();
  });

  for (final (kind, error) in [
    ('final edit', 'editor_rejected'),
    ('draft', 'incomplete_dictation'),
  ]) {
    test('a rejected $kind releases the same editor for a new take', () async {
      platform.commitGate = Completer<bool>()..complete(false);
      await controller.start();
      clients.single.controller.add(const LiveTranscriptionPartial('First'));
      if (kind == 'final edit') {
        clients.single.onFinish = const LiveTranscriptionFinal('First');
      }
      await controller.stop();
      expect(controller.state.errorCode, error);
      expect(platform.recovering, kind == 'draft');
      expect(platform.clears, ['editor-1']);

      platform.commitGate = null;
      await controller.start();
      clients.last.controller.add(const LiveTranscriptionFinal('Second'));
      await controller.stop();
      expect(platform.commits.map((edit) => edit.text), ['First', 'Second']);
      expect(platform.recovering, isFalse);
      expect(controller.state.phase, DictationPhase.ready);
    });
  }

  test('drops pending old text before composing in the next editor', () async {
    final compositionGate = Completer<bool>();
    platform.compositionGate = compositionGate;
    await controller.start();
    clients.single.controller.add(const LiveTranscriptionPartial('Alter Text'));
    clients.single.controller.add(
      const LiveTranscriptionPartial('Veralteter Entwurf'),
    );

    platform.changeEditor(
      const KeyboardEditorState(
        sessionId: 'editor-2',
        visible: true,
        supported: true,
        microphoneGranted: true,
      ),
    );
    await pumpEventQueue();
    expect(platform.clears, isEmpty);

    compositionGate.complete(true);
    await pumpEventQueue();
    expect(platform.compositions.map((entry) => entry.text), ['Alter Text']);
    expect(platform.clears, ['editor-1']);
    expect(controller.state.phase, DictationPhase.ready);

    await controller.start();
    clients.last.controller.add(const LiveTranscriptionPartial('Neuer Text'));
    await controller.stop();

    expect(platform.compositions.last.sessionId, 'editor-2');
    expect(platform.compositions.last.text, 'Neuer Text');
    expect(platform.commits.single, (
      sessionId: 'editor-2',
      text: 'Neuer Text',
    ));
  });
}

Future<void> _verifyBufferedSession({required bool pill}) async {
  controller.dispose();
  await repository.update(
    (settings) => settings.copyWith(
      transcription: const TranscriptionSettings(
        provider: RemoteProviderId.openai,
        models: {RemoteProviderId.openai: 'gpt-audio'},
      ),
    ),
  );
  controller = DictationController(
    settingsRepository: repository,
    platform: platform,
    pill: pill,
  );
  await controller.initialize();
  var calls = 0;
  final mock = MockClient((request) async {
    calls++;
    expect(jsonDecode(request.body)['model'], 'gpt-audio');
    return http.Response(
      jsonEncode({
        'choices': [
          {
            'message': {'content': 'One result'},
          },
        ],
      }),
      200,
    );
  });
  await http.runWithClient(() async {
    await controller.start();
    platform.emitAudio([1, 2]);
    await pumpEventQueue();
    await controller.cancel();
    expect(calls, 0);
    expect(platform.commits, isEmpty);
    await controller.start();
    expect(platform.starts.last.sampleRate, 16000);
    platform.emitAudio([3, 4, 5, 6]);
    await pumpEventQueue();
    expect(calls, 0);
    await Future.wait([controller.stop(), controller.stop()]);
    expect(calls, 1);
    expect(platform.compositions, isEmpty);
    expect(platform.commits.single, (
      sessionId: 'editor-1',
      text: 'One result',
    ));
    expect(controller.state.phase, DictationPhase.ready);
  }, () => mock);
}
