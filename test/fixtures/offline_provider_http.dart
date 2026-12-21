import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:transcriber/data/catalog/dictation_mode.dart';
import 'package:transcriber/data/catalog/remote_catalog.dart';
import 'package:transcriber/data/models/remote_provider.dart';

const offlineProviderKey = 'offline-fixture';

final class OfflineProviderHttp extends http.BaseClient {
  OfflineProviderHttp(this.provider);

  final RemoteProviderId provider;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final url = request.url;
    if (!url.isScheme('https') || url.port != 443 || url.userInfo.isNotEmpty) {
      throw http.ClientException('Unexpected offline fixture origin.');
    }
    final result = switch ((url.host, request.method)) {
      ('api.github.com', 'GET')
          when url.path == '/repos/boommasterxd/transcriber/releases' =>
        const [],
      ('api.openai.com', _)
          when provider == RemoteProviderId.openai &&
              request.headers['authorization'] ==
                  'Bearer $offlineProviderKey' =>
        _openAi(request),
      ('generativelanguage.googleapis.com', _)
          when provider == RemoteProviderId.google &&
              request.headers['x-goog-api-key'] == offlineProviderKey =>
        _gemini(request),
      _ => null,
    };
    if (result == null) {
      throw http.ClientException('Unexpected offline fixture request.');
    }
    await request.finalize().drain<void>();
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(result))),
      200,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );
  }

  String get _fileModel => RemoteCatalog.asrDefault(provider);
  String get _liveModel => DictationMode.modelFor(provider, _fileModel);
  String get _summaryModel => RemoteCatalog.summaryDefault(provider);
  List<String> get _models => [_fileModel, _liveModel, _summaryModel];

  static const _summary =
      '{"title":"Synthetic audio",'
      '"gist":"The sample describes a green notebook.",'
      '"points":["The notebook is green."],"todos":[]}';

  Object? _openAi(http.BaseRequest request) =>
      switch ((request.method, request.url.path)) {
        ('GET', '/v1/models') => {
          'data': [
            for (final id in _models) {'id': id},
          ],
        },
        ('POST', '/v1/audio/transcriptions') => {
          'text': 'OpenAI file fixture. The notebook is green.',
        },
        ('POST', '/v1/chat/completions') => {
          'choices': [
            {
              'message': {'content': _summary},
            },
          ],
        },
        _ => null,
      };

  Object? _gemini(http.BaseRequest request) =>
      switch ((request.method, request.url.path)) {
        ('GET', '/v1beta/models') => {
          'models': [
            for (final id in _models)
              {
                'name': 'models/$id',
                'supportedGenerationMethods': [
                  id == _liveModel ? 'bidiGenerateContent' : 'generateContent',
                ],
              },
          ],
        },
        ('POST', '/v1beta/interactions') => {
          'status': 'completed',
          'steps': [
            {
              'type': 'model_output',
              'content': [
                {
                  'type': 'text',
                  'text': 'Gemini file fixture. The notebook is green.',
                },
              ],
            },
          ],
        },
        ('POST', final path)
            when path == '/v1beta/models/$_summaryModel:generateContent' =>
          {
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': _summary},
                  ],
                },
              },
            ],
          },
        _ => null,
      };
}
