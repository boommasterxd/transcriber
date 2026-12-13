import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:test/test.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/data/models/speech_preferences.dart';
import 'package:transcriber/services/dictation/clean_dictation_client.dart';
import 'package:transcriber/services/dictation/live_transcription.dart';
import 'package:transcriber/services/remote/openai_client.dart';

import '../../state/dictation_test_support.dart';
import '../remote/http_test_client.dart';
import 'live_test_support.dart';

void main() {
  test('automatic cleanup keeps German time and makes no text call', () async {
    final session = _Session(CleanupMode.automatic);
    session.submit('Ähm, Treffen um drei .');
    session.submit('Um, hi there !');
    await session.client.finish();
    expect(session.finals, ['Treffen um drei.', 'hi there!']);
    expect(session.httpClient.requests, isEmpty);
  });

  test(
    'edits only final turns, coalesces queued turns and drains on stop',
    () async {
      final session = _Session(CleanupMode.advanced);
      session.source.controller.add(const LiveTranscriptionPartial('draft'));
      expect(session.httpClient.requests, isEmpty);
      session.submit('one');
      await session.started.future;
      session.submit('two');
      session.source.onFinish = const LiveTranscriptionFinal('three');
      final finish = session.client.finish();
      expect(session.finals, isEmpty);
      session.gate.complete(_reply('One.'));
      await finish;
      expect(session.finals, ['One.', 'Two three.']);
      final requests = session.httpClient.requests.cast<http.Request>();
      expect(requests, hasLength(2));
      final last = jsonDecode(requests.last.body);
      expect(last['model'], 'gpt-4.1-nano');
      expect(jsonDecode(last['messages'][1]['content'] as String), {
        'text': 'two three',
        'spellings': ['Kubernetes'],
      });
    },
  );

  test('a rejected edit preserves speech and makes no retry', () async {
    final session = _Session(CleanupMode.advanced);
    session.submit('First phrase');
    await session.started.future;
    session.gate.complete(jsonResponse({}, statusCode: 429));
    session.submit('Second phrase');
    await session.client.finish();
    expect(session.finals, ['First phrase', 'Second phrase']);
    expect(session.httpClient.requests, hasLength(1));
  });

  test('cancelling never commits a late edit or submits queued text', () async {
    final session = _Session(CleanupMode.advanced);
    session.submit('First');
    await session.started.future;
    session.submit('Second');
    await session.client.close();
    session.gate.complete(_reply('First.'));
    await session.client.finish();
    expect(session.finals, isEmpty);
    expect(session.httpClient.requests, hasLength(1));
  });
}

http.StreamedResponse _reply(String text) => jsonResponse({
  'choices': [
    {
      'message': {
        'content': jsonEncode({'text': text}),
      },
    },
  ],
});

class _Session {
  _Session(CleanupMode mode) {
    final config = LiveTranscriptionConfig(
      provider: RemoteProviderId.openai,
      modelId: 'gpt-transcribe',
      credentials: const DictationCredentials('fixture'),
      languageCode: null,
      speech: SpeechPreferences(
        dictation: mode,
        editor: const (
          provider: RemoteProviderId.openai,
          modelId: 'gpt-4.1-nano',
        ),
        words: const ['Kubernetes'],
      ),
    );
    final editor = OpenAiClient(apiKey: config.apiKey, httpClient: httpClient);
    client = CleanDictationClient(source, config, editor);
    events = collectEvents(client);
    addTearDown(client.close);
  }

  final source = FakeLiveTranscriptionClient();
  final gate = Completer<http.StreamedResponse>();
  final started = Completer<void>();
  late final httpClient = RecordingHttpClient((_) async {
    if (started.isCompleted) return _reply('Two three.');
    started.complete();
    return gate.future;
  });
  late final CleanDictationClient client;
  late final List<LiveTranscriptionEvent> events;

  void submit(String text) =>
      source.controller.add(LiveTranscriptionFinal(text));
  Iterable<String> get finals =>
      events.whereType<LiveTranscriptionFinal>().map((event) => event.text);
}
