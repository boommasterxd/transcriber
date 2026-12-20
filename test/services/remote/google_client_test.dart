import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:transcriber/data/catalog/remote_catalog.dart';
import 'package:transcriber/data/models/app_settings.dart';
import 'package:transcriber/data/models/processing_speed.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/data/models/speech_preferences.dart';
import 'package:transcriber/services/remote/audio_upload.dart';
import 'package:transcriber/services/remote/google_client.dart';
import 'package:transcriber/services/service_exceptions.dart';

import 'http_test_client.dart';
import 'remote_test_support.dart';

void main() {
  _registerSummaryTest();
  _registerTranscriptionTest();
  _registerMultimodalTranscriptionTest();
  _registerProviderErrorTest();
}

void _registerSummaryTest() {
  test(
    'uses generateContent for summaries with header authentication',
    () => _testSummary(ProcessingSpeed.standard),
  );
  test(
    'requests Gemini priority only for a faster text choice',
    () => _testSummary(ProcessingSpeed.fast),
  );
}

Future<void> _testSummary(ProcessingSpeed speed) async {
  final httpClient = scriptedHttpClient([
    jsonResponse({
      'candidates': [
        {
          'content': {
            'parts': [
              {'text': 'summary'},
            ],
          },
        },
      ],
    }),
  ]);
  final client = GoogleClient(apiKey: 'secret-key', httpClient: httpClient);

  final result = await client.summarize(
    speed: speed,
    systemPrompt: 'system',
    userPrompt: 'user',
    modelId: RemoteCatalog.chatDefault(RemoteProviderId.google),
  );
  final captured = httpClient.requests.single as http.Request;

  expect(result, 'summary');
  expect(captured.url.path, '/v1beta/models/gemini-4-hydrogen:generateContent');
  expect(captured.headers['x-goog-api-key'], 'secret-key');
  expect(captured.url.queryParameters, isEmpty);
  expect(jsonDecode(captured.body), {
    'store': false,
    if (speed == ProcessingSpeed.fast) 'service_tier': 'priority',
    'systemInstruction': {
      'parts': [
        {'text': 'system'},
      ],
    },
    'contents': [
      {
        'role': 'user',
        'parts': [
          {'text': 'user'},
        ],
      },
    ],
    'generationConfig': {
      'responseMimeType': 'application/json',
      'maxOutputTokens': 1024,
      'thinkingConfig': {'thinkingLevel': 'LOW'},
    },
  });
}

void _registerTranscriptionTest() {
  for (final mode in CleanupMode.values) {
    test(
      'Gemini uses the recording mode ${mode.name} and deletes the remote file',
      () => _testTranscription(mode),
    );
  }
}

Future<void> _testTranscription(CleanupMode mode) async {
  const expectedMimeType = 'audio/wav';
  final modelId = const AppSettings().asrModelId(RemoteProviderId.google);
  await withGeminiFileUpload(
    prefix: 'gemini-test-',
    action: (file) async {
      final deletionStarted = Completer<void>();
      final deletionBody = StreamController<List<int>>(
        onListen: deletionStarted.complete,
      );
      final httpClient = scriptedHttpClient([
        jsonResponse(
          {},
          headers: {'x-goog-upload-url': googleUploadUrl('session')},
        ),
        jsonResponse({
          'file': {
            'name': 'files/test-audio',
            'uri': 'https://files.test/test-audio',
            'mimeType': expectedMimeType,
            'state': 'PROCESSING',
          },
        }),
        jsonResponse({'state': 'ACTIVE'}),
        jsonResponse({
          'status': 'completed',
          'steps': [
            {
              'type': 'model_output',
              'content': [
                {'type': 'text', 'text': 'Transcript'},
              ],
            },
          ],
        }),
        http.StreamedResponse(deletionBody.stream, 200),
      ]);
      final client = http.runWithClient(
        () => GoogleClient(apiKey: 'secret-key', pollInterval: Duration.zero),
        () => httpClient,
      );
      var resultReturned = false;
      final speech = SpeechPreferences(
        cleanup: CleanupModes(
          recordings: mode,
          dictation: mode == CleanupMode.off
              ? CleanupMode.automatic
              : CleanupMode.off,
        ),
      );
      final pending = client
          .transcribeAudio(
            AudioUpload.file(file.path, speech: speech),
            modelId: modelId,
            languageCode: 'de',
          )
          .whenComplete(() {
            client.close();
            resultReturned = true;
          });
      try {
        await deletionStarted.future;
        await Future<void>(() {});
        expect(resultReturned, isTrue);
        expect(httpClient.closeCalls, 0);
      } finally {
        await deletionBody.close();
      }
      final result = await pending;
      await Future<void>(() {});
      expect(httpClient.closeCalls, 1);
      _expectTranscriptionRequests(httpClient.requests, expectedMimeType, mode);
      expect(result.text, 'Transcript');
      expect(result.segments.single.text, 'Transcript');
    },
  );
}

void _expectTranscriptionRequests(
  List<http.BaseRequest> requests,
  String expectedMimeType,
  CleanupMode mode,
) {
  expect(requests, hasLength(5));
  expect(requests[0].url.path, '/upload/v1beta/files');
  expect(
    requests[0].headers['X-Goog-Upload-Header-Content-Type'],
    expectedMimeType,
  );
  expect(requests[1].url.toString(), googleUploadUrl('session'));
  expect(requests[1].headers['Content-Type'], expectedMimeType);
  expect(requests[2].method, 'GET');
  expect(requests[2].url.path, '/v1beta/files/test-audio');
  expect(requests[3].url.path, '/v1beta/interactions');
  expect(requests[4].method, 'DELETE');
  for (final request in requests) {
    final uploadsBytes = request.url.queryParameters.containsKey('upload_id');
    expect(request.url.queryParameters.containsKey('key'), isFalse);
    expect(
      request.headers['x-goog-api-key'],
      uploadsBytes ? isNull : 'secret-key',
    );
    expect(request.followRedirects, isFalse);
  }
  final interaction =
      jsonDecode((requests[3] as http.Request).body) as Map<String, dynamic>;
  expect(interaction['model'], 'gemini-transcribe-1');
  expect(interaction['store'], isFalse);
  expect((interaction['input'] as List).single['type'], 'audio');
  expect((interaction['input'] as List).single['mime_type'], expectedMimeType);
  expect(interaction['generation_config']['transcription_config'], {
    'mode': {'type': mode == CleanupMode.off ? 'verbatim' : 'smart'},
    'language_codes': ['de-DE', 'en-US'],
  });
}

void _registerMultimodalTranscriptionTest() {
  test(
    'prompts a general multimodal Gemini model without transcription config',
    _testMultimodalTranscription,
  );
}

Future<void> _testMultimodalTranscription() async {
  await withTemporaryAudio(
    prefix: 'gemini-multimodal-',
    action: (file) async {
      late List<int> body;
      final httpClient = RecordingHttpClient(
        (_) async => jsonResponse({
          'status': 'completed',
          'steps': [
            {
              'content': [
                {'type': 'text', 'text': 'General transcript'},
              ],
            },
          ],
        }),
        readBody: (stream) async => body = await stream.toBytes(),
      );
      final client = GoogleClient(apiKey: 'key', httpClient: httpClient);

      const model = (
        provider: RemoteProviderId.google,
        modelId: 'gemini-3.8-flash',
      );
      final speeds = const ProcessingSpeeds().select(
        RemoteStage.transcription,
        model,
        ProcessingSpeed.fast,
      );
      final result = await client.transcribeAudio(
        AudioUpload.file(
          file.path,
          speech: SpeechPreferences(
            speeds: speeds,
            format: TranscriptFormat.structured,
            words: const ['Nordlicht', 'Test "data":""'],
          ),
        ),
        modelId: model.modelId,
        languageCode: 'en',
      );
      final request = httpClient.requests.single;
      expect(request.url.path, '/v1beta/interactions');
      expect(request.headers['x-goog-api-key'], 'key');
      expect(request.followRedirects, isFalse);
      expect(request.contentLength, body.length);
      final interaction = jsonDecode(utf8.decode(body)) as Map<String, dynamic>;
      final input = interaction['input'] as List;

      expect(interaction['store'], isFalse);
      expect(interaction['service_tier'], 'priority');
      expect(input, hasLength(2));
      expect((input.first as Map)['type'], 'text');
      expect((input.first as Map)['text'], contains('Main language: English.'));
      expect((input.first as Map)['text'], contains('Nordlicht'));
      expect((input.first as Map)['text'], contains('No Markdown'));
      expect(input.last, {
        'type': 'audio',
        'mime_type': 'audio/wav',
        'data': base64Encode([1]),
      });
      expect(interaction, isNot(contains('generation_config')));
      expect(result.text, 'General transcript');
    },
  );
}

void _registerProviderErrorTest() {
  test(
    'cleans up the uploaded file when interaction fails',
    _testProviderError,
  );
}

Future<void> _testProviderError() async {
  await withGeminiFileUpload(
    prefix: 'gemini-error-',
    action: (file) async {
      final httpClient = scriptedHttpClient([
        jsonResponse(
          {},
          headers: {'x-goog-upload-url': googleUploadUrl('error')},
        ),
        jsonResponse({
          'file': {
            'name': 'files/error',
            'uri': 'https://files.test/error',
            'state': 'ACTIVE',
          },
        }),
        textResponse(
          '{"error":{"message":"token=secret-key"}}',
          statusCode: 500,
        ),
        jsonResponse({}),
      ]);
      final client = GoogleClient(apiKey: 'secret-key', httpClient: httpClient);

      await expectLater(
        client.transcribe(file.path, modelId: 'gemini-3.5-transcribe'),
        throwsA(
          isA<RemoteApiException>().having(
            (error) => error.message,
            'message',
            isNot(contains('secret-key')),
          ),
        ),
      );
      expect(httpClient.requests, hasLength(4));
    },
  );
}
