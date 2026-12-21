import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/data/models/speech_preferences.dart';
import 'package:transcriber/services/dictation/google_live_transcription_client.dart';
import 'package:transcriber/services/dictation/live_transcription.dart';

import 'live_test_support.dart';

late LiveClientTestHarness<GoogleLiveTranscriptionClient> harness;
FakeLiveSocket get socket => harness.socket;
GoogleLiveTranscriptionClient get client => harness.client;
List<LiveTranscriptionEvent> get events => harness.events;

void main() {
  setUp(() async {
    harness = LiveClientTestHarness.create(
      (connector) => GoogleLiveTranscriptionClient(
        const LiveTranscriptionConfig(
          provider: RemoteProviderId.google,
          modelId: 'gemini-transcribe-1',
          credentials: DictationCredentials('secret-google-key'),
          languageCode: null,
          speech: SpeechPreferences(words: ['BigQuery']),
        ),
        connector: connector.call,
      ),
    );
  });

  tearDown(() => harness.close());

  _registerTranscriptionTests();
  _registerFinalizationTests();
}

void _registerTranscriptionTests() {
  test('uses Gemini Transcribe Live 1 for 16 kHz dictation', () async {
    await _connectGoogleClient();

    final setup = jsonDecode(socket.sent.first) as Map<String, dynamic>;
    expect(setup['setup']['model'], 'models/gemini-transcribe-live-1');
    expect(setup['setup']['inputAudioTranscription'], {
      'languageCodes': <String>[],
      'mode': 'SMART',
      'customVocabulary': ['BigQuery'],
    });

    client.addAudio(Uint8List.fromList([4, 5, 6]));
    socket.controller.add(
      jsonEncode({
        'serverContent': {
          'interimInputTranscription': {'text': 'Guten'},
        },
      }),
    );
    socket.controller.add(
      jsonEncode({
        'serverContent': {
          'inputTranscription': {'text': 'Guten Tag'},
        },
      }),
    );
    await pumpEventQueue();

    final audio = jsonDecode(socket.sent[1]) as Map<String, dynamic>;
    expect(audio['realtimeInput']['audio']['mimeType'], 'audio/pcm;rate=16000');
    expect(base64Decode(audio['realtimeInput']['audio']['data'] as String), [
      4,
      5,
      6,
    ]);
    expect(events.whereType<LiveTranscriptionPartial>().single.text, 'Guten');
    expect(events.whereType<LiveTranscriptionFinal>().single.text, 'Guten Tag');
  });
}

void _registerFinalizationTests() {
  test(
    'all surfaces finish an acknowledged turn without a second event',
    () async {
      await _connectGoogleClient();
      client.addAudio(Uint8List(20));
      socket.controller.add(
        jsonEncode({
          'serverContent': {
            'inputTranscription': {'text': 'Ready'},
            'turnComplete': true,
            'interactionStatus': 'IDLE',
          },
        }),
      );
      await pumpEventQueue();
      var done = false;
      final finish = client.finish().then((_) => done = true);
      await pumpEventQueue();
      expect(done, isTrue);
      await finish;
      expect(
        jsonDecode(socket.sent.last)['realtimeInput']['audioStreamEnd'],
        true,
      );
    },
  );

  testWidgets('digital silence ends without an error or transcript', (
    tester,
  ) async {
    await _startTimedStream(tester);
    final finish = client.finish();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    await finish;
    expect(events.whereType<LiveTranscriptionFailure>(), isEmpty);
    expect(events.whereType<LiveTranscriptionFinal>(), isEmpty);
  });

  _registerBacklogTest();
  _registerInFlightFinalTests();
  _registerNoiseTest();
  _registerEmptyTurnTests();
  _registerBoundaryTest();
  _registerNewTurnTests();
}

void _registerInFlightFinalTests() {
  const first = '{"serverContent":{"inputTranscription":{"text":"First"}}}';
  for (final scenario in ['confirmed', 'new draft', 'replay']) {
    testWidgets('a final while writing the end marker: $scenario', (
      tester,
    ) async {
      await _startTimedStream(tester);
      if (scenario == 'replay') {
        socket.controller.add(first);
        await tester.pump();
      }
      client.addAudio(Uint8List(640)..[1] = 100);
      await tester.pump();
      final gate = socket.sendGate = Completer<void>();
      var done = false;
      final finish = client.finish().then((_) => done = true);
      await tester.pump();
      expect(socket.sent.last, contains('audioStreamEnd'));
      socket.controller.add(first);
      if (scenario == 'new draft') {
        socket.controller.add(
          '{"serverContent":{"interimInputTranscription":{"text":"Second"}}}',
        );
      }
      await tester.pump();
      expect(done, isFalse);
      gate.complete();
      await tester.pump();
      final revised = scenario != 'confirmed';
      expect(done, !revised);
      if (scenario == 'new draft') {
        expect(client.recordingConfirmed, isFalse);
      }
      if (scenario == 'replay') {
        // A second replay after the drain is still not the missing word.
        socket.controller.add(first);
        await tester.pump(const Duration(milliseconds: 100));
        expect(done, isFalse);
      }
      if (revised) {
        socket.controller.add(
          '{"serverContent":{"inputTranscription":{"text":"First. Second."}}}',
        );
        await tester.pump();
      }
      await finish;
      expect(client.recordingConfirmed, isTrue);
      expect(
        events.whereType<LiveTranscriptionFinal>().last.text,
        revised ? 'First. Second.' : 'First',
      );
    });
  }
}

Future<void> _startTimedStream(WidgetTester tester) async {
  final connecting = client.connect();
  await tester.pump();
  socket.controller.add('{"setupComplete":{}}');
  await tester.pump();
  await connecting;
  client.addAudio(Uint8List(640));
  await tester.pump();
}

void _registerBacklogTest() {
  testWidgets('a queued end marker and a late draft protect the last word', (
    tester,
  ) async {
    await _startTimedStream(tester);
    void content(Map<String, Object> message) =>
        socket.controller.add(jsonEncode({'serverContent': message}));
    content({
      'inputTranscription': {'text': 'First'},
      'turnComplete': true,
    });
    await tester.pump();
    final gate = socket.sendGate = Completer<void>();
    client.addAudio(Uint8List(640));
    client.addAudio(Uint8List(640)..[1] = 50);
    var done = false;
    final finish = client.finish().then((_) => done = true);
    // This final cannot cover the audible frame still awaiting transport.
    content({
      'inputTranscription': {'text': 'First.'},
      'turnComplete': true,
    });
    await tester.pump(const Duration(seconds: 1));
    expect(done, isFalse);
    gate.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(done, isFalse);
    content({
      'interimInputTranscription': {'text': 'Sec'},
    });
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(done, isFalse);
    content({
      'inputTranscription': {'text': 'First. Second.'},
    });
    await tester.pump();
    await finish;
    expect(
      events.whereType<LiveTranscriptionFinal>().last.text,
      'First. Second.',
    );
  });
}

void _registerNoiseTest() {
  testWidgets('steady noise can settle but never masks speech after a final', (
    tester,
  ) async {
    await _startTimedStream(tester);
    final random = Random(81);
    final noise = ByteData(640);
    for (var i = 0; i < noise.lengthInBytes; i += 2) {
      noise.setInt16(i, random.nextInt(601) - 300, Endian.little);
    }
    for (var i = 0; i < 21; i++) {
      client.addAudio(noise.buffer.asUint8List());
    }
    await tester.pump();
    socket.controller.add(
      '{"serverContent":{"inputTranscription":{"text":"First"},"turnComplete":true}}',
    );
    await tester.pump();
    client.addAudio(noise.buffer.asUint8List());
    expect(client.recordingConfirmed, isTrue);
    client.addAudio(Uint8List(640)..[1] = 100);
    expect(client.recordingConfirmed, isFalse);
    socket.controller.add(
      '{"serverContent":{"inputTranscription":{"text":"Last"},"turnComplete":true}}',
    );
    await tester.pump();
    client.addAudio(noise.buffer.asUint8List());
    expect(client.recordingConfirmed, isFalse);
    // Re-learn the noise floor after a distinct spoken frame.
    for (var i = 0; i < 20; i++) {
      client.addAudio(noise.buffer.asUint8List());
    }
    expect(client.recordingConfirmed, isTrue);
    client.addAudio(Uint8List(640)..[1] = 100);
    for (var i = 0; i < 25; i++) {
      client.addAudio(noise.buffer.asUint8List());
    }
    expect(client.recordingConfirmed, isFalse);
    await tester.pump();
    socket.controller.add(
      '{"serverContent":{"inputTranscription":{"text":"Done"},"turnComplete":true}}',
    );
    await tester.pump();
    for (var i = 0; i < 25; i++) {
      client.addAudio(noise.buffer.asUint8List());
    }
    var done = false;
    final finish = client.finish().then((_) {
      done = true;
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    expect(done, isTrue);
    await finish;
  });
}

void _registerBoundaryTest() {
  testWidgets('a late draft gets its own revision window after a boundary', (
    tester,
  ) async {
    await _startTimedStream(tester);
    socket.controller.add(
      '{"serverContent":{"inputTranscription":{"text":"First."}}}',
    );
    await tester.pump();
    var done = false;
    final finish = client.finish().then((_) => done = true);
    await tester.pump();
    socket.controller.add(
      '{"serverContent":{"interimInputTranscription":{"text":"Second"},'
      '"turnComplete":true}}',
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(done, isFalse);
    await tester.pump(const Duration(milliseconds: 200));
    expect(done, isTrue);
    await finish;
    expect(client.recordingConfirmed, isFalse);
    expect(events.whereType<LiveTranscriptionPartial>().last.text, 'Second');
  });

  testWidgets('a late boundary shortens an existing wait after quiet PCM', (
    tester,
  ) async {
    await _startTimedStream(tester);
    socket.controller.add(
      '{"serverContent":{"inputTranscription":{"text":"Complete"}}}',
    );
    await tester.pump();
    client.addAudio(Uint8List(9600));
    var done = false;
    final finish = client.finish().then((_) => done = true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 25));
    socket.controller.add('{"serverContent":{"turnComplete":true}}');
    await tester.pump();
    expect(done, isFalse);
    await tester.pump(const Duration(milliseconds: 150));
    expect(done, isTrue);
    await finish;
    expect(events.whereType<LiveTranscriptionFinal>().single.text, 'Complete');
  });
}

void _registerNewTurnTests() {
  testWidgets('a quiet tail can settle once processing ends after stop', (
    tester,
  ) async {
    await _startTimedStream(tester);
    socket.controller.add(
      '{"serverContent":{"inputTranscription":{"text":"Done"},'
      '"interactionStatus":"IN_PROGRESS"}}',
    );
    await tester.pump();
    client.addAudio(Uint8List(640));
    var done = false;
    final finish = client.finish().then((_) => done = true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(done, isFalse);
    socket.controller.add('{"serverContent":{"turnComplete":true}}');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(done, isTrue);
    await finish;
    expect(events.whereType<LiveTranscriptionFinal>().single.text, 'Done');
  });

  test('idle cannot finalize a draft and unblocks a pending final', () async {
    await _connectGoogleClient();
    client.addAudio(Uint8List(20));
    var done = false;
    final finishing = client.finish().then((_) => done = true);
    await pumpEventQueue();
    Future<void> status(String status, {String? field}) async {
      socket.controller.add(
        jsonEncode({
          'serverContent': {
            'interactionStatus': status,
            ?field: {'text': 'Last word'},
          },
        }),
      );
      await pumpEventQueue();
    }

    await status('IN_PROGRESS', field: 'interimInputTranscription');
    await status('IDLE');
    expect(done, isFalse);
    await status('IN_PROGRESS', field: 'inputTranscription');
    expect(done, isFalse);
    await status('IDLE');
    expect(done, isTrue);
    await finishing;
    expect(events.whereType<LiveTranscriptionFinal>().single.text, 'Last word');
  });

  test('a previous final cannot cut off audio from a new turn', () async {
    await _connectGoogleClient();
    void confirm(String text) => socket.controller.add(
      jsonEncode({
        'serverContent': {
          'inputTranscription': {'text': text},
        },
      }),
    );
    client.addAudio(Uint8List(20));
    confirm('One');
    await pumpEventQueue();
    client.addAudio(Uint8List(20));
    var done = false;
    final finish = client.finish().then((_) => done = true);
    await pumpEventQueue();
    expect(done, isFalse);
    socket.controller.add('{"serverContent":{"turnComplete":true}}');
    await pumpEventQueue();
    expect(done, isFalse);
    confirm('One two');
    await finish;
    expect(events.whereType<LiveTranscriptionFinal>().last.text, 'One two');
  });

  test('signals stream end and completes when the server finalizes', () async {
    await _connectGoogleClient();

    final finishing = client.finish();
    await pumpEventQueue();
    expect(jsonDecode(socket.sent.last), {
      'realtimeInput': {'audioStreamEnd': true},
    });
    socket.controller.add(
      jsonEncode({
        'serverContent': {'turnComplete': true},
      }),
    );
    await finishing;
  });
}

Future<void> _connectGoogleClient() =>
    connectLiveClient(client, socket, {'setupComplete': {}});

void _registerEmptyTurnTests() {
  for (final speech in [false, true]) {
    testWidgets('empty idle turn protects possible speech=$speech', (
      tester,
    ) async {
      await _startTimedStream(tester);
      if (speech) client.addAudio(Uint8List(640)..[1] = 100);
      await _addQuietNoise(tester);
      var done = false;
      final finish = client.finish().then((_) => done = true);
      await tester.pump();
      socket.controller.add(
        '{"serverContent":{"turnComplete":true,"interactionStatus":"IDLE"}}',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      expect(done, !speech);
      expect(client.recordingConfirmed, isFalse);
      if (speech) {
        socket.controller.add(
          '{"serverContent":{"inputTranscription":{"text":"Last"},"turnComplete":true}}',
        );
        await tester.pump();
        expect(events.whereType<LiveTranscriptionFinal>(), isNotEmpty);
      }
      await finish;
    });
  }
}

Future<void> _addQuietNoise(WidgetTester tester) async {
  final random = Random(81);
  for (var frame = 0; frame < 20; frame++) {
    final noise = ByteData(640);
    for (var i = 0; i < noise.lengthInBytes; i += 2) {
      noise.setInt16(i, random.nextInt(41) - 20, Endian.little);
    }
    client.addAudio(noise.buffer.asUint8List());
    await tester.pump(const Duration(milliseconds: 20));
  }
}
