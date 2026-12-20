import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:transcriber/data/models/speech_preferences.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/services/dictation/buffered_dictation_client.dart';
import 'package:transcriber/services/dictation/live_transcription.dart';
import 'package:transcriber/services/dictation/live_transcription_client_factory.dart';
import 'package:transcriber/services/remote/google_client.dart';
import 'package:transcriber/services/remote/openai_client.dart';
import 'package:transcriber/services/remote/remote_cancellation.dart';

import '../remote/http_test_client.dart';
import 'live_test_support.dart';

const _google = LiveTranscriptionConfig(
  provider: RemoteProviderId.google,
  modelId: 'gemini-3.8-flash',
  credentials: DictationCredentials('fixture'),
  languageCode: 'de-DE',
  speech: SpeechPreferences(words: ['Lübeck']),
);
const _pageBytes = 64 * 1024;

void main() {
  test('discarding buffered Gemini audio never opens a transport', () async {
    final session = createLiveTranscriptionClient(_google);
    expect(session, isA<BufferedDictationClient>());
    await http.runWithClient(() async {
      await session.connect();
      session.addAudio(Uint8List(32000));
      await session.close();
      await session.finish();
    }, () => fail('Discard must not create an HTTP client.'));
  });
  test('one finish uploads one WAV to the exact Gemini model', _gemini);
  test('advanced cleanup uses its own provider after upload', _advanced);
  test(
    'discarding during upload stops more PCM and blocks late text',
    _cancelUpload,
  );
  test(
    'rejects broken PCM rather than uploading a truncated dictation',
    () async {
      final client = BufferedDictationClient(
        _google,
        createClient: (_, _) => fail('Unexpected upload'),
      );
      final events = collectEvents(client);
      await client.connect();
      client.addAudio(Uint8List(2));
      client.addAudio(Uint8List(1));
      await client.finish();
      expect(events.single, isA<LiveTranscriptionFailure>());
      await client.close();
    },
  );
}

Future<void> _gemini() async {
  final bodies = <Uint8List>[];
  final transport = RecordingHttpClient(
    _googleResponse,
    readBody: (body) async => bodies.add(await body.toBytes()),
  );
  final client = BufferedDictationClient(
    _google,
    createClient: (provider, key) {
      expect(provider, RemoteProviderId.google);
      return GoogleClient(apiKey: key, httpClient: transport);
    },
  );
  final events = collectEvents(client);
  await client.connect();
  final frame = Uint8List(2 * _pageBytes + 2)
    ..[0] = 11
    ..[_pageBytes] = 13
    ..last = 29;
  client.addAudio(frame);
  frame.last = 0;
  client.addAudio(Uint8List.fromList([7, 8]));
  expect(transport.requests, isEmpty);
  await Future.wait([client.finish(), client.finish()]);
  await client.close();
  expect((events.single as LiveTranscriptionFinal).text, 'Ähm, Example');
  final request = jsonDecode(utf8.decode(bodies.single)) as Map;
  final input = request['input'] as List;
  final audio = input.last as Map;
  expect(audio['mime_type'], 'audio/wav');
  final wave = base64Decode(audio['data'] as String);
  expect(ascii.decode(wave.take(4).toList()), 'RIFF');
  final header = ByteData.sublistView(wave);
  expect(header.getUint32(24, Endian.little), 16000);
  expect(header.getUint32(40, Endian.little), 2 * _pageBytes + 4);
  expect(wave.length, 2 * _pageBytes + 4 + 44);
  expect(wave[44], 11);
  expect(wave[44 + _pageBytes], 13);
  expect(wave.sublist(wave.length - 3), [29, 7, 8]);
  expect(request['model'], _google.modelId);
  expect(request['store'], isFalse);
  expect(input.first['text'], contains('Main language: German.'));
  expect(input.first['text'], contains('Lübeck'));
  expect(request.containsKey('generation_config'), isFalse);
  expect(transport.requests.single.contentLength, bodies.single.length);
}

Future<http.StreamedResponse> _googleResponse(http.BaseRequest request) async {
  expect(request.url.path, '/v1beta/interactions');
  return jsonResponse({
    'steps': [
      {
        'content': [
          {'type': 'text', 'text': 'Ähm, Example'},
        ],
      },
    ],
    'status': 'completed',
  });
}

Future<void> _advanced() async {
  final audioTransport = RecordingHttpClient(_googleResponse);
  final editorTransport = RecordingHttpClient(
    (_) async => jsonResponse({
      'choices': [
        {
          'message': {'content': '{"text":"Example."}'},
        },
      ],
    }),
  );
  final client = BufferedDictationClient(
    LiveTranscriptionConfig(
      provider: _google.provider,
      modelId: _google.modelId,
      credentials: const DictationCredentials('asr', cleanup: 'editor'),
      languageCode: _google.languageCode,
      speech: _google.speech.copyWith(
        cleanup: const CleanupModes(dictation: CleanupMode.advanced),
        editor: (provider: RemoteProviderId.openai, modelId: 'gpt-4.1-mini'),
      ),
    ),
    createClient: (provider, key) => switch (provider) {
      RemoteProviderId.google => GoogleClient(
        apiKey: key,
        httpClient: audioTransport,
      ),
      RemoteProviderId.openai => OpenAiClient(
        apiKey: key,
        httpClient: editorTransport,
      ),
    },
  );
  addTearDown(client.close);
  final events = collectEvents(client);
  await client.connect();
  client.addAudio(Uint8List(2));
  expect(editorTransport.requests, isEmpty);
  await client.finish();

  final request = editorTransport.requests.single as http.Request;
  expect(request.headers['authorization'], 'Bearer editor');
  final body = jsonDecode(request.body);
  expect(body['model'], 'gpt-4.1-mini');
  expect(jsonDecode(body['messages'].last['content'] as String), {
    'text': 'Ähm, Example',
    'spellings': ['Lübeck'],
  });
  expect((events.single as LiveTranscriptionFinal).text, 'Example.');
}

Future<void> _cancelUpload() async {
  final reading = Completer<http.ByteStream>();
  final releaseResponse = Completer<void>();
  final transport = RecordingHttpClient(
    (_) async => jsonResponse({'text': 'Discarded'}),
    readBody: (body) {
      reading.complete(body);
      return releaseResponse.future;
    },
  );
  final client = BufferedDictationClient(
    const LiveTranscriptionConfig(
      provider: RemoteProviderId.openai,
      modelId: 'gpt-4o-transcribe-diarize',
      credentials: DictationCredentials('fixture'),
      languageCode: null,
    ),
    createClient: (_, key) => OpenAiClient(apiKey: key, httpClient: transport),
  );
  final events = collectEvents(client);
  await client.connect();
  client.addAudio(Uint8List(3 * _pageBytes));
  expect(transport.requests, isEmpty);
  final finished = expectLater(
    client.finish(),
    throwsA(isA<LiveConnectionException>()),
  );
  final chunks = StreamIterator(await reading.future);
  try {
    while (await chunks.moveNext()) {
      if (chunks.current.length == _pageBytes) break;
    }
    expect(chunks.current, hasLength(_pageBytes));
    await client.close();
    await expectLater(
      chunks.moveNext(),
      throwsA(isA<RemoteRequestCancelledException>()),
    );
  } finally {
    await chunks.cancel();
    releaseResponse.complete();
  }
  await finished;
  expect(transport.requests.single.url.path, '/v1/audio/transcriptions');
  expect(events, isEmpty);
}
