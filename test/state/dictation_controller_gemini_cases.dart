part of 'dictation_controller_test.dart';

/// Exercise the production model selection, WebSocket protocol, cleanup and
/// editor queue together. Only the transport and Android editor are fakes.
void _registerGeminiTests() {
  test(
    'a repeated SMART snapshot at stop cannot swallow the next words',
    _repeatedSnapshotAtStop,
  );

  test('AI editing receives only the last Gemini document', _advancedGemini);
  test('the pill formats only the final revised transcript', _formattedPill);

  test(
    'Gemini streams drafts and revises earlier words before stop',
    _reviseDraft,
  );

  test('a fresh Gemini socket replaces only its own dictation', () async {
    final sockets = await _startGemini();
    await _geminiText(sockets.single, 'Erster Satz.');
    await sockets.single.controller.close();
    await pumpEventQueue();
    expect(sockets, hasLength(2));
    await _geminiText(sockets.last, 'Zweiter.');
    await _geminiText(sockets.last, 'Korrigierter Satz.');
    expect(platform.compositions.last.text, 'Erster Satz. Korrigierter Satz.');
    await _geminiText(sockets.last, null);
    expect(platform.compositions.last.text, 'Erster Satz.');
    await controller.cancel();
    expect(platform.clears, ['editor-1']);
    expect(platform.commits, isEmpty);
  });

  test('a spoken deletion clears the current Gemini draft', () async {
    final socket = (await _startGemini()).single;
    await _geminiText(socket, 'Entwurf.');
    await _geminiText(socket, null);
    expect(platform.clears, ['editor-1']);
    await _finishGemini(socket);
    expect(platform.commits, isEmpty);
  });

  test(
    'verbatim keyboard turns append and do not replace earlier speech',
    () async {
      final socket = (await _startGemini(mode: CleanupMode.off)).single;
      await _sendVerbatimTurns(socket);
      expect(platform.compositions.last.text, 'Ähm, eins. Zwei.');
      await _finishGemini(socket);
      expect(platform.commits.single.text, 'Ähm, eins. Zwei.');
    },
  );

  test(
    'the pill can revise and clear its draft without touching text',
    () async {
      final socket = (await _startGemini(pill: true)).single;
      expect(socket.sent.single, contains('SMART'));
      await _geminiText(socket, 'Erster Entwurf.');
      await _geminiText(socket, 'Neu.');
      expect(controller.state.preview, 'Neu.');
      await _geminiText(socket, null);
      expect(controller.state.preview, isEmpty);
      expect(platform.compositions, isEmpty);
      expect(platform.clears, isEmpty);
      await _finishGemini(socket);
      expect(platform.commits, isEmpty);
    },
  );
}

Future<void> _reviseDraft() async {
  final sockets = await _startGemini();
  final socket = sockets.single;
  expect(platform.starts.single.sampleRate, 16000);
  final setup = jsonDecode(socket.sent.single)['setup'];
  expect(setup['model'], 'models/gemini-transcribe-live-1');
  expect(setup['inputAudioTranscription'], {
    'languageCodes': ['de-DE', 'en-US'],
    'mode': 'SMART',
    'customVocabulary': ['Lübeck'],
  });
  platform.emitAudio([1, 2, 3, 4]);
  await pumpEventQueue();
  expect(
    jsonDecode(socket.sent.last)['realtimeInput']['audio']['data'],
    base64Encode([1, 2, 3, 4]),
  );
  await _geminiText(socket, 'Am Di', interim: true);
  expect(platform.compositions.single.text, 'Am Di');
  await _geminiText(socket, 'Am Dienstag.');
  await _geminiText(socket, 'Nein, Mittwoch', interim: true);
  expect(platform.compositions.last.text, 'Am Dienstag. Nein, Mittwoch');
  await _geminiText(socket, 'Am Mittwoch.');
  expect(platform.compositions.last.text, 'Am Mittwoch.');
  expect(platform.commits, isEmpty);
  final stopping = controller.stop();
  await pumpEventQueue();
  expect(jsonDecode(socket.sent.last)['realtimeInput']['audioStreamEnd'], true);
  await _geminiText(socket, 'Am Mittwoch in Lübeck.');
  await stopping;
  expect(platform.compositions.last.text, 'Am Mittwoch.');
  expect(platform.commits.single.text, 'Am Mittwoch in Lübeck.');
  expect(platform.clears, isEmpty);
}

Future<void> _formattedPill() async {
  final socket = (await _startGemini(
    pill: true,
    format: TranscriptFormat.markdown,
  )).single;
  await _geminiText(socket, 'Einkaufsliste: Tee, Brot und Obst.');
  await _geminiText(socket, 'Wichtig: Milch.', interim: true);
  expect(platform.commits, isEmpty);
  expect(controller.state.preview, endsWith('Wichtig: Milch.'));
  await _geminiText(socket, 'Einkaufsliste: Tee, Brot und Hafermilch.');
  await _finishGemini(socket);
  expect(
    platform.commits.single.text,
    '## Einkaufsliste\n\n- Tee\n- Brot\n- Hafermilch.',
  );
}

Future<void> _repeatedSnapshotAtStop() async {
  final socket = (await _startGemini(format: TranscriptFormat.structured))
      .single;
  await _geminiText(socket, 'Wir treffen uns.');
  await _geminiText(socket, 'Am Freitag', interim: true);
  expect(platform.compositions.last.text, 'Wir treffen uns. Am Freitag');
  final stopping = controller.stop();
  await pumpEventQueue();
  await _geminiText(socket, 'Wir treffen uns.');
  await _geminiText(socket, 'Wir treffen uns. Am Freitag. Außerdem reden wir.');
  await stopping;
  expect(
    platform.commits.single.text,
    'Wir treffen uns. Am Freitag.\n\nAußerdem reden wir.',
  );
}

Future<List<FakeLiveSocket>> _startGemini({
  bool pill = false,
  CleanupMode mode = CleanupMode.automatic,
  TranscriptFormat format = TranscriptFormat.standard,
}) async {
  await repository.setApiKey(RemoteProviderId.google, 'synthetic-google-key');
  await repository.update(
    (s) => s.copyWith(
      transcription: const TranscriptionSettings(
        provider: RemoteProviderId.google,
        language: TranscriptionLanguage.de,
      ),
    ),
  );
  await repository.saveSpeechPreferences(
    SpeechPreferences(
      cleanup: CleanupModes(dictation: mode),
      format: format,
      words: const ['Lübeck'],
      editor: mode == CleanupMode.advanced
          ? (provider: RemoteProviderId.openai, modelId: 'gpt-4.1-mini')
          : null,
    ),
  );
  final sockets = <FakeLiveSocket>[];
  controller = DictationController(
    settingsRepository: repository,
    platform: platform,
    pill: pill,
    reconnectDelays: const [Duration.zero],
    clientFactory: (config) => createLiveTranscriptionClient(
      config,
      connector: (uri, headers, _) async {
        expect(uri.host, 'generativelanguage.googleapis.com');
        expect(uri.query, isEmpty);
        expect(headers['x-goog-api-key'], 'synthetic-google-key');
        final socket = FakeLiveSocket();
        sockets.add(socket);
        socket.controller.onListen = () {
          socket.controller.add('{"setupComplete":{}}');
        };
        return socket;
      },
    ),
  );
  await controller.initialize();
  expect(controller.state.modelId, 'gemini-transcribe-live-1');
  await controller.start();
  expect(controller.state.phase, DictationPhase.recording);
  return sockets;
}

Future<void> _advancedGemini() async {
  final requests = <http.Request>[];
  late FakeLiveSocket socket;
  final editor = MockClient((request) async {
    requests.add(request);
    // An interim result after the revision deadline cannot extend the
    // document currently being edited or turn it back into a draft.
    if (!socket.closed) await _geminiText(socket, 'Late', interim: true);
    return http.Response(
      jsonEncode({
        'choices': [
          {
            'message': {'content': '{"text":"Morgen um acht."}'},
          },
        ],
      }),
      200,
    );
  });
  await http.runWithClient(() async {
    socket = (await _startGemini(
      mode: CleanupMode.advanced,
      format: TranscriptFormat.markdown,
    )).single;
    final setup = jsonDecode(socket.sent.single)['setup'];
    expect(setup['inputAudioTranscription']['mode'], 'SMART');
    await _geminiText(socket, 'Morgen', interim: true);
    expect(platform.compositions.last.text, 'Morgen');
    expect(requests, isEmpty);
    await _geminiText(socket, 'morgen um sieben');
    await _geminiText(socket, 'morgen um acht');
    expect(requests, isEmpty);
    await _finishGemini(socket);
    expect(requests.single.body, isNot(contains('sieben')));
    expect(requests.single.body, contains('morgen um acht'));
    expect(requests.single.url.host, 'api.openai.com');
    expect(jsonDecode(requests.single.body)['model'], 'gpt-4.1-mini');
    expect(requests.single.body, contains('Markdown lists'));
    expect(platform.commits.single.text, 'Morgen um acht.');
    expect(platform.recovering, isFalse);
  }, () => editor);
}

Future<void> _sendVerbatimTurns(FakeLiveSocket socket) async {
  final setup = jsonDecode(socket.sent.single)['setup'];
  expect(setup['inputAudioTranscription']['mode'], 'VERBATIM');
  await _geminiText(socket, 'Ähm', interim: true);
  await _geminiText(socket, 'Ähm, eins.');
  await _geminiText(socket, 'Zwei.');
}

Future<void> _geminiText(
  FakeLiveSocket socket,
  String? text, {
  bool interim = false,
}) async {
  if (socket.sent.length == 1) {
    platform.emitAudio([1, 0]);
    await pumpEventQueue();
  }
  final field = interim ? 'interimInputTranscription' : 'inputTranscription';
  socket.controller.add(
    jsonEncode({
      'serverContent': {
        field: {'text': ?text},
      },
    }),
  );
  await pumpEventQueue();
}

Future<void> _finishGemini(FakeLiveSocket socket) async {
  final stopping = controller.stop();
  await pumpEventQueue();
  socket.controller.add('{"serverContent":{"turnComplete":true}}');
  await stopping;
  expect(controller.state.phase, DictationPhase.ready);
}
