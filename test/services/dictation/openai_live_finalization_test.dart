import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/data/models/speech_preferences.dart';
import 'package:transcriber/services/dictation/live_transcription.dart';
import 'package:transcriber/services/dictation/openai_live_transcription_client.dart';

import 'live_test_support.dart';
import 'openai_live_test_support.dart';

late LiveClientTestHarness<OpenAiLiveTranscriptionClient> harness;

void main() {
  setUp(() async {
    harness = createOpenAiHarness(
      speech: const SpeechPreferences(words: ['Lübeck']),
    );
    await connectLiveClient(harness.client, harness.socket, {
      'type': 'session.updated',
    });
  });
  tearDown(() => harness.close());

  test(
    'only digital silence after a confirmed phrase skips the next commit',
    () async {
      final client = harness.client;
      client.addAudio(Uint8List(36000)..[1] = 50);
      client.addAudio(Uint8List(12000));
      await pumpEventQueue();
      int commits() => harness.socket.sent
          .where((s) => s.contains('input_audio_buffer.commit'))
          .length;
      expect(commits(), 1);
      await _committed('one');
      await _completed('one', 'First');
      client.addAudio(Uint8List(4800));
      await client.finish();
      expect(commits(), 1);
      expect(_finals(), ['First']);
    },
  );

  test('even a low nonzero tail needs confirmation', () async {
    await _finishTurn('one', 'First');
    harness.client.addAudio(Uint8List(9600)..[0] = 1);
    final finish = harness.client.finish();
    await pumpEventQueue();
    expect(harness.socket.sent.last, contains('input_audio_buffer.commit'));
    await _committed('two');
    await _completed('two', 'last word');
    await finish;
    expect(_finals(), ['First', 'last word']);
  });

  _registerSilenceTest();
  _registerLateTurnTests();
  test(
    'keyboard receives a corrected GPT turn while dictation continues',
    _liveCorrections,
  );
  test('Realtime Whisper sends only its supported language hint', () async {
    await harness.close();
    harness = createOpenAiHarness(
      modelId: 'gpt-realtime-whisper',
      speech: const SpeechPreferences(words: ['Lübeck']),
    );
    await connectLiveClient(harness.client, harness.socket, {
      'type': 'session.updated',
    });
    final setup = jsonDecode(harness.socket.sent.single);
    expect(setup['session']['audio']['input']['transcription'], {
      'model': 'gpt-realtime-whisper',
      'delay': 'low',
      'language': 'de',
    });
  });
  test(
    'keeps the selected OpenAI model and drains the tail after a pause',
    () => _verifyTurns(continuous: false),
  );
  test(
    'the pill obtains confirmed phrases from continuous OpenAI before stop',
    () => _verifyTurns(continuous: true),
  );
  test(
    'a missing final response fails within the configured timeout',
    () async {
      await harness.close();
      harness = createOpenAiHarness(finalizationTimeout: Duration.zero);
      await connectLiveClient(harness.client, harness.socket, {
        'type': 'session.updated',
      });
      _appendAudio();

      await expectLater(
        harness.client.finish(),
        throwsA(isA<TimeoutException>()),
      );
    },
  );
}

Future<void> _liveCorrections() async {
  harness.client.addAudio(Uint8List(32000)..fillRange(0, 32000, 42));
  await _draft('first', 'Wir fahren nach Lüb');
  harness.client.addAudio(Uint8List(16000));
  await pumpEventQueue();
  expect(harness.socket.sent.last, contains('input_audio_buffer.commit'));
  await _committed('first');
  _appendAudio();
  await _draft('second', 'Morgen');
  final drafts = harness.events.whereType<LiveTranscriptionPartial>();
  expect(drafts.last.text, 'Wir fahren nach Lüb');
  expect(drafts.last.following, 'Morgen');
  await _completed('first', 'Wir fahren nach Lübeck.');
  expect(_finals(), ['Wir fahren nach Lübeck.']);
  expect(drafts.last.text, 'Morgen');
  expect(drafts.last.following, isEmpty);
  await _draft('second', ' früh');
  expect(drafts.last.text, 'Morgen früh');
  final finish = harness.client.finish();
  await _committed('second');
  await _completed('second', 'Morgen früh.');
  await finish;
  expect(_finals(), ['Wir fahren nach Lübeck.', 'Morgen früh.']);
}

Future<void> _draft(String id, String delta) async {
  harness.socket.controller.add(
    jsonEncode({
      'type': 'conversation.item.input_audio_transcription.delta',
      'item_id': id,
      'delta': delta,
    }),
  );
  await pumpEventQueue();
}

void _registerSilenceTest() {
  test('silence during a pending turn waits for its final only', () async {
    final client = harness.client;
    client.addAudio(Uint8List(36000)..[1] = 50);
    client.addAudio(Uint8List(12000));
    client.addAudio(Uint8List(4800));
    var done = false;
    final finish = client.finish().then((_) => done = true);
    await _committed('one');
    expect(done, isFalse);
    await _completed('one', 'Last word');
    expect(_finals(), ['Last word']);
    expect(
      harness.socket.sent.where((s) => s.contains('input_audio_buffer.commit')),
      hasLength(1),
    );
    await finish;
  });
}

void _registerLateTurnTests() {
  test('an early tail final waits for its ID and the preceding turn', () async {
    final client = harness.client;
    client.addAudio(Uint8List(32000)..fillRange(0, 32000, 42));
    client.addAudio(Uint8List(16000));
    _appendAudio();
    var done = false;
    final finish = client.finish().then((_) => done = true);
    final commits = harness.socket.sent.where(
      (message) => message.contains('input_audio_buffer.commit'),
    );
    await pumpEventQueue();
    expect(commits, hasLength(1));
    await _committed('one');
    expect(commits, hasLength(2));
    await _completed('two', 'Second.');
    await _committed('one');
    await _committed('two');
    await _completed('two', 'Duplicate.');
    expect(
      harness.events.whereType<LiveTranscriptionPartial>().last.following,
      'Second.',
    );
    expect(_finals(), isEmpty);
    expect(done, isFalse);
    await _completed('one', 'First.');
    await finish;
    expect(_finals(), ['First.', 'Second.']);
  });

  test('an empty stop buffer never releases the previous turn', () async {
    final client = harness.client;
    client.addAudio(Uint8List(48000)..[1] = 100);
    client.addAudio(Uint8List(16000));
    await _committed('speech');
    _appendAudio();
    var done = false;
    final finish = client.finish().then((_) => done = true);
    harness.socket.controller.add(
      jsonEncode({
        'type': 'error',
        'error': {
          'code': 'input_audio_buffer_commit_empty',
          'event_id': 'finish-2',
        },
      }),
    );
    await pumpEventQueue();
    expect(done, isFalse);
    await _completed('speech', 'Last word.');
    await finish;
    expect(_finals(), ['Last word.']);
  });

  test('a duplicate older final cannot finish a newer audio turn', () async {
    expect(
      harness.connector.uri,
      Uri.parse('wss://api.openai.com/v1/realtime?intent=transcription'),
    );
    expect(jsonDecode(harness.socket.sent.first), {
      'type': 'session.update',
      'session': {
        'type': 'transcription',
        'audio': {
          'input': {
            'format': {'type': 'audio/pcm', 'rate': 24000},
            'transcription': {
              'model': 'gpt-live-transcribe',
              'delay': 'low',
              'languages': ['de', 'en'],
              'keywords': ['Lübeck'],
              'prompt': contains('final spoken correction'),
            },
            'turn_detection': null,
          },
        },
      },
    });
    await _finishTurn('older', 'First.');
    _appendAudio();
    var finished = false;
    final finishing = harness.client.finish().then((_) => finished = true);
    await _committed('newer');
    await _completed('older', 'First.');

    expect(harness.socket.sent.last, contains('input_audio_buffer.commit'));
    expect(finished, isFalse);
    expect(_finals(), ['First.']);
    await _completed('newer', 'Second.');
    await finishing;

    expect(_finals(), ['First.', 'Second.']);
  });
}

Future<void> _finishTurn(String itemId, String transcript) async {
  _appendAudio();
  final finishing = harness.client.finish();
  await _committed(itemId);
  await _completed(itemId, transcript);
  await finishing;
}

void _appendAudio() => harness.client.addAudio(Uint8List.fromList([1, 2]));

Future<void> _committed(String itemId) async {
  harness.socket.controller.add(
    jsonEncode({'type': 'input_audio_buffer.committed', 'item_id': itemId}),
  );
  await pumpEventQueue();
}

Future<void> _completed(String itemId, String transcript) async {
  harness.socket.controller.add(
    jsonEncode({
      'type': 'conversation.item.input_audio_transcription.completed',
      'item_id': itemId,
      'transcript': transcript,
    }),
  );
  await pumpEventQueue();
}

List<String> _finals() => harness.events
    .whereType<LiveTranscriptionFinal>()
    .map((event) => event.text)
    .toList();

Future<void> _verifyTurns({required bool continuous}) async {
  await harness.close();
  final model = continuous ? 'gpt-live-transcribe' : 'gpt-4o-transcribe';
  harness = createOpenAiHarness(
    modelId: model,
    speech: const SpeechPreferences(format: TranscriptFormat.markdown),
    pill: continuous,
  );
  await connectLiveClient(harness.client, harness.socket, {
    'type': 'session.updated',
  });
  final setup = jsonDecode(harness.socket.sent.first);
  expect(setup['session']['audio']['input']['transcription'], {
    'model': model,
    'prompt': allOf(
      contains('without filler words'),
      contains('Markdown lists'),
    ),
    if (continuous) 'delay': 'low',
    if (continuous) 'languages': ['de', 'en'] else 'language': 'de',
  });
  harness.client.addAudio(Uint8List(32000)..fillRange(0, 32000, 42));
  harness.client.addAudio(Uint8List(16000));
  await pumpEventQueue();
  expect(harness.socket.sent.last, contains('input_audio_buffer.commit'));
  await _committed('speech');
  // Keep even the quietest non-zero tail while the first turn is pending.
  harness.client.addAudio(Uint8List(6400)..[6398] = 1);
  final finish = harness.client.finish();
  await _completed('speech', 'One');
  expect(_finals(), ['One']);
  expect(harness.socket.sent.last, contains('input_audio_buffer.commit'));
  await _committed('tail');
  await _completed('tail', 'Two');
  await finish;
  expect(_finals(), ['One', 'Two']);
}
