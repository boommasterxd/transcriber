import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:transcriber/data/models/processing_speed.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/data/models/speech_preferences.dart';
import 'package:transcriber/services/dictation/clean_dictation_client.dart';
import 'package:transcriber/services/dictation/live_transcription.dart';
import 'package:transcriber/services/remote/openai_client.dart';

import '../remote/http_test_client.dart';
import 'live_test_support.dart';

const _editor = (provider: RemoteProviderId.openai, modelId: 'gpt-6.2-sol');

void main() {
  test(
    'uses the confirmed dictionary and speed, then commits in order',
    () async {
      final response = Completer<http.StreamedResponse>();
      var calls = 0;
      final fixture = _fixture(
        (_) => ++calls == 1
            ? response.future
            : Future.value(
                jsonResponse({'error': 'unavailable'}, statusCode: 503),
              ),
      );
      fixture.source.emit(const LiveTranscriptionFinal('hallo'));
      fixture.source.emit(const LiveTranscriptionPartial('draft'));
      fixture.source.emit(const LiveTranscriptionFinal('aus Lübeck'));
      final finishing = fixture.client.finish();
      await pumpEventQueue();
      expect(fixture.transport.requests, hasLength(2));
      expect(fixture.events, isEmpty);

      response.complete(
        jsonResponse({
          'status': 'completed',
          'output': [
            {
              'type': 'message',
              'content': [
                {'type': 'output_text', 'text': '{"text":"Hallo"}'},
              ],
            },
          ],
        }),
      );
      await finishing;
      expect(fixture.finals, ['Hallo', 'aus Lübeck']);
      expect(fixture.transport.requests, hasLength(2));
      final request = fixture.transport.requests.first as http.Request;
      final body = jsonDecode(request.body);
      expect(request.url.path, '/v1/responses');
      expect(body['service_tier'], 'ultrafast');
      expect(jsonDecode(body['input'] as String), {
        'text': 'hallo',
        'spellings': ['Lübeck'],
      });
    },
  );

  test(
    'disconnect restores queued original text before reconnecting',
    () async {
      final (fixture, started, response) = _pendingEdit();
      fixture.source.emit(const LiveTranscriptionFinal('First'));
      fixture.source.emit(const LiveTranscriptionFinal('second'));
      await started;
      fixture.source.emit(const LiveTranscriptionDisconnected());
      expect(fixture.finals, ['First', 'second']);
      expect(fixture.events.last, isA<LiveTranscriptionDisconnected>());

      response.complete(jsonResponse({}, statusCode: 503));
      await fixture.client.finish();
      expect(fixture.finals, ['First', 'second']);
      expect(fixture.transport.requests, hasLength(1));
    },
  );

  test('only the newest held draft follows a corrected turn', () async {
    final (fixture, started, response) = _pendingEdit();
    fixture.source.emit(const LiveTranscriptionFinal('First.'));
    await started;
    fixture.source.emit(const LiveTranscriptionPartial('Se'));
    fixture.source.emit(const LiveTranscriptionPartial('Second'));
    response.complete(jsonResponse({}, statusCode: 503));
    await fixture.client.finish();
    expect(fixture.finals, ['First.']);
    expect(
      fixture.events.whereType<LiveTranscriptionPartial>().single.text,
      'Second',
    );
    expect(fixture.transport.requests, hasLength(1));
  });

  test('closing discards queued text and suppresses late replies', () async {
    final (fixture, started, response) = _pendingEdit();
    fixture.source.emit(const LiveTranscriptionFinal('Discard this'));
    await started;
    await fixture.client.close();
    response.complete(jsonResponse({}, statusCode: 503));
    await fixture.client.finish();
    expect(fixture.events, isEmpty);
  });
}

(_Fixture, Future<void>, Completer<http.StreamedResponse>) _pendingEdit() {
  final response = Completer<http.StreamedResponse>();
  final started = Completer<void>();
  final fixture = _fixture((_) {
    started.complete();
    return response.future;
  });
  return (fixture, started.future, response);
}

_Fixture _fixture(RequestHandler respond) {
  final source = _Source();
  final transport = RecordingHttpClient(respond);
  final client = CleanDictationClient(
    source,
    LiveTranscriptionConfig(
      provider: RemoteProviderId.google,
      modelId: 'gemini-transcribe-live-1',
      credentials: const DictationCredentials('asr', cleanup: 'editor'),
      languageCode: null,
      speech: SpeechPreferences(
        cleanup: const CleanupModes(dictation: CleanupMode.advanced),
        words: const ['Lübeck'],
        editor: _editor,
        speeds: const ProcessingSpeeds().select(
          RemoteStage.cleanup,
          _editor,
          ProcessingSpeed.ultrafast,
        ),
      ),
    ),
    createClient: (provider, key) {
      expect(provider, _editor.provider);
      expect(key, 'editor');
      return OpenAiClient(apiKey: key, httpClient: transport);
    },
  );
  addTearDown(client.close);
  return _Fixture(source, client, transport, collectEvents(client));
}

class _Fixture {
  _Fixture(this.source, this.client, this.transport, this.events);

  final _Source source;
  final CleanDictationClient client;
  final RecordingHttpClient transport;
  final List<LiveTranscriptionEvent> events;

  Iterable<String> get finals =>
      events.whereType<LiveTranscriptionFinal>().map((event) => event.text);
}

class _Source implements LiveTranscriptionClient {
  final _events = StreamController<LiveTranscriptionEvent>.broadcast(
    sync: true,
  );

  void emit(LiveTranscriptionEvent event) => _events.add(event);

  @override
  Stream<LiveTranscriptionEvent> get events => _events.stream;
  @override
  void addAudio(Uint8List pcm) {}
  @override
  Future<void> connect() async {}
  @override
  Future<void> finish() async {}
  @override
  Future<void> close() => _events.close();
}
