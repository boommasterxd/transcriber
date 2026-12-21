import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:transcriber/data/models/processing_speed.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/data/models/speech_preferences.dart';
import 'package:transcriber/services/remote/openai_client.dart';
import 'package:transcriber/services/service_exceptions.dart';
import 'package:transcriber/services/transcription/text_cleanup.dart';

import 'http_test_client.dart';

const _sol = (provider: RemoteProviderId.openai, modelId: 'gpt-6.2-sol');
const _stage = RemoteStage.summary;
const _base = ProcessingSpeeds();

void main() {
  test(
    'a paid choice survives storage only for the selected task and model',
    () {
      final speeds = _base.select(_stage, _sol, ProcessingSpeed.ultrafast);
      final stored = SpeechPreferences.decode(
        SpeechPreferences(speeds: speeds).encode(),
      ).forProvider(RemoteProviderId.google).speeds;
      expect(
        stored.forModel(_stage, _sol.provider, _sol.modelId),
        ProcessingSpeed.ultrafast,
      );
      expect(
        stored.forModel(_stage, _sol.provider, 'gpt-6-astra'),
        ProcessingSpeed.standard,
      );
      expect(
        stored.forModel(_stage, RemoteProviderId.google, _sol.modelId),
        ProcessingSpeed.standard,
      );
      expect(
        stored.forModel(RemoteStage.cleanup, _sol.provider, _sol.modelId),
        ProcessingSpeed.standard,
      );
      expect(
        stored.select(_stage, _sol, ProcessingSpeed.standard).encode(),
        isEmpty,
      );
      expect(
        ProcessingSpeeds.decode({'transcription': speeds.encode()['summary']})
            .encode(),
        isEmpty,
      );
      final original = ProcessingSpeeds.decode({
        'summary': {
          'provider': 'openai',
          'model': _sol.modelId,
          'speed': 'ultrafast',
        },
      });
      const second = (
        provider: RemoteProviderId.openai,
        modelId: 'gpt-6.3-astra',
      );
      final both = ProcessingSpeeds.decode(
        original.select(_stage, second, ProcessingSpeed.fast).encode(),
      );
      expect(
        both.forModel(_stage, second.provider, second.modelId),
        ProcessingSpeed.fast,
      );
      expect(
        both.select(_stage, second, ProcessingSpeed.standard).encode(),
        speeds.encode(),
      );
      expect(SpeechPreferences.decode('{"words":[]}').speeds.encode(), isEmpty);
    },
  );

  _fastRequests();
  _ultrafastRequests();
}

void _fastRequests() {
  test(
    'only eligible OpenAI requests set Fast and no automatic upgrade occurs',
    () async {
      final transport = RecordingHttpClient(
        (_) async => jsonResponse({
          'choices': [
            {
              'message': {'content': 'done'},
            },
          ],
        }),
      );
      final client = OpenAiClient(apiKey: 'test', httpClient: transport);
      for (final (id, speed) in [
        ('gpt-4.1-mini', ProcessingSpeed.fast),
        ('gpt-4.1-mini', ProcessingSpeed.ultrafast),
        ('gpt-4.1-nano', ProcessingSpeed.fast),
        (_sol.modelId, ProcessingSpeed.fast),
        ('gpt-6.2-astra', ProcessingSpeed.fast),
        (_sol.modelId, ProcessingSpeed.standard),
      ]) {
        await client.summarize(
          systemPrompt: 'Test',
          userPrompt: 'Example',
          modelId: id,
          speed: speed,
        );
      }
      expect(
        transport.requests.cast<http.Request>().map(
          (r) => jsonDecode(r.body)['service_tier'],
        ),
        ['fast', null, null, 'fast', null, null],
      );
      for (final request in transport.requests.cast<http.Request>()) {
        expect(jsonDecode(request.body)['store'], isFalse);
      }
    },
  );
}

void _ultrafastRequests() {
  test('Ultra Fast cleanup extracts the result with storage off', () async {
    final transport = RecordingHttpClient(
      (_) async => jsonResponse({
        'status': 'completed',
        'output': [
          {'type': 'reasoning'},
          {
            'type': 'message',
            'content': [
              {'type': 'output_text', 'text': '{"text":"Hello."}'},
            ],
          },
        ],
      }),
    );
    final prefs = SpeechPreferences(
      editor: _sol,
      cleanup: const CleanupModes(recordings: CleanupMode.advanced),
      speeds: _base.select(
        RemoteStage.cleanup,
        _sol,
        ProcessingSpeed.ultrafast,
      ),
    );
    final cleanup = TextCleanup(
      prefs,
      OpenAiClient(apiKey: 'test', httpClient: transport),
    );
    expect(await cleanup.refine('hello', null), 'Hello.');
    final request = transport.requests.single as http.Request;
    final body = jsonDecode(request.body);
    expect(request.url.path, '/v1/responses');
    expect(body['service_tier'], 'ultrafast');
    expect(body['model'], _sol.modelId);
    expect(body['store'], isFalse);
    expect(body['text']['format']['type'], 'json_object');
    expect(jsonDecode(body['input'] as String)['text'], 'hello');
  });

  test(
    'an incomplete Ultra Fast response never triggers a billable retry',
    () async {
      final transport = RecordingHttpClient(
        (_) async => jsonResponse({'status': 'incomplete', 'output': []}),
      );
      final client = OpenAiClient(apiKey: 'test', httpClient: transport);
      await expectLater(
        client.summarize(
          systemPrompt: 'Test',
          userPrompt: 'Example',
          modelId: _sol.modelId,
          speed: ProcessingSpeed.ultrafast,
        ),
        throwsA(isA<RemoteApiException>()),
      );
      expect(transport.requests, hasLength(1));
    },
  );
}
