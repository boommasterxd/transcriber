import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:test/test.dart';
import 'package:transcriber/data/models/speech_preferences.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/services/dictation/buffered_dictation_client.dart';
import 'package:transcriber/services/dictation/live_transcription.dart';
import 'package:transcriber/services/dictation/live_transcription_client_factory.dart';
import 'package:transcriber/services/remote/google_client.dart';
import 'package:transcriber/services/remote/openai_client.dart';

import '../remote/http_test_client.dart';
import 'live_test_support.dart';

const _google = LiveTranscriptionConfig(
  provider: RemoteProviderId.google,
  modelId: 'gemini-transcribe-1',
  credentials: DictationCredentials('fixture'),
  languageCode: 'de-DE',
  speech: SpeechPreferences(words: ['Lübeck']),
);

void main() {
  test('discarding the Google default never constructs a transport', () async {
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
  test('cancellation during the final request blocks late text', _cancelUpload);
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
  final frame = Uint8List(65538)..last = 29;
  client.addAudio(frame);
  frame.last = 0;
  client.addAudio(Uint8List.fromList([7, 8]));
  expect(transport.requests, isEmpty);
  await Future.wait([client.finish(), client.finish()]);
  await client.close();
  expect((events.single as LiveTranscriptionFinal).text, 'Example');
  final request = jsonDecode(utf8.decode(bodies.single)) as Map;
  final audio = (request['input'] as List).single as Map;
  expect(audio['mime_type'], 'audio/wav');
  final wave = base64Decode(audio['data'] as String);
  expect(ascii.decode(wave.take(4).toList()), 'RIFF');
  final header = ByteData.sublistView(wave);
  expect(header.getUint32(24, Endian.little), 16000);
  expect(header.getUint32(40, Endian.little), 65540);
  expect(wave.length, 65540 + 44);
  expect(wave.sublist(wave.length - 3), [29, 7, 8]);
  expect(request['model'], _google.modelId);
  expect(request['store'], isFalse);
  expect(request['generation_config']['transcription_config'], {
    'language_codes': ['de-DE'],
    'custom_vocabulary': ['Lübeck'],
    'mode': {'type': 'smart'},
  });
  expect(transport.requests.single.contentLength, bodies.single.length);
}

Future<http.StreamedResponse> _googleResponse(http.BaseRequest request) async {
  expect(request.url.path, '/v1beta/interactions');
  return jsonResponse({
    'steps': [
      {
        'content': [
          {'type': 'text', 'text': 'Example'},
        ],
      },
    ],
    'status': 'completed',
  });
}

Future<void> _cancelUpload() async {
  final response = Completer<http.StreamedResponse>();
  final started = Completer<void>();
  final transport = RecordingHttpClient((request) {
    started.complete();
    return response.future;
  });
  final client = BufferedDictationClient(
    const LiveTranscriptionConfig(
      provider: RemoteProviderId.openai,
      modelId: 'gpt-audio',
      credentials: DictationCredentials('fixture'),
      languageCode: null,
    ),
    createClient: (_, key) => OpenAiClient(apiKey: key, httpClient: transport),
  );
  final events = collectEvents(client);
  await client.connect();
  client.addAudio(Uint8List(3200));
  expect(transport.requests, isEmpty);
  final finished = expectLater(
    client.finish(),
    throwsA(isA<LiveConnectionException>()),
  );
  await started.future;
  await client.close();
  response.complete(
    jsonResponse({
      'choices': [
        {
          'message': {'content': 'Discarded'},
        },
      ],
    }),
  );
  await finished;
  expect(transport.requests.single.url.path, '/v1/chat/completions');
  expect(events, isEmpty);
}
