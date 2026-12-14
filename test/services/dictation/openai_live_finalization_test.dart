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
  expect(drafts.single.text, 'Wir fahren nach Lüb');
  await _completed('first', 'Wir fahren nach Lübeck.');
  expect(_finals(), ['Wir fahren nach Lübeck.']);
  expect(drafts.last.text, 'Morgen');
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

void _registerLateTurnTests() {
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
              'languages': ['de'],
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
    requireFinalSegments: continuous,
  );
  await connectLiveClient(harness.client, harness.socket, {
    'type': 'session.updated',
  });
  final setup = jsonDecode(harness.socket.sent.first);
  expect(setup['session']['audio']['input']['transcription'], {
    'model': model,
    'prompt': contains('without filler words'),
    if (continuous) 'delay': 'low',
    if (continuous) 'languages': ['de'] else 'language': 'de',
  });
  harness.client.addAudio(Uint8List(32000)..fillRange(0, 32000, 42));
  harness.client.addAudio(Uint8List(16000));
  await pumpEventQueue();
  expect(harness.socket.sent.last, contains('input_audio_buffer.commit'));
  await _committed('speech');
  harness.client.addAudio(Uint8List(6400));
  final finish = harness.client.finish();
  await _completed('speech', 'One');
  expect(_finals(), ['One']);
  expect(harness.socket.sent.last, contains('input_audio_buffer.commit'));
  await _committed('tail');
  await _completed('tail', 'Two');
  await finish;
  expect(_finals(), ['One', 'Two']);
}
