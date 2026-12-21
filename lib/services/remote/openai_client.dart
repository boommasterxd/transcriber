import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../../data/models/processing_speed.dart'
    show RemoteStage, supportsSpeed;
import '../../data/models/remote_provider.dart';
import '../../data/models/transcript_note.dart';
import '../../data/models/transcription_result.dart';
import '../audio/lossless_wave.dart';
import '../service_exceptions.dart';
import 'inline_audio_request.dart';
import 'mime_utils.dart';
import 'model_catalog_listing.dart';
import 'provider_model_capabilities.dart';
import 'remote_api_client.dart';
import 'remote_audio_limits.dart';
import 'remote_http.dart';
import 'transcription_prompt.dart';

/// Direct REST client for OpenAI's chat and transcription endpoints.
class OpenAiClient
    with ModelCatalogListing, TranscriptionProviderClient
    implements RemoteProviderClient {
  OpenAiClient({required this.apiKey, http.Client? httpClient})
    : _http = httpClient ?? http.Client(),
      _ownsHttp = httpClient == null;

  final String apiKey;
  final http.Client _http;
  final bool _ownsHttp;
  bool _closed = false;

  @override
  void close() {
    if (_closed) return;
    _closed = true;
    if (_ownsHttp) _http.close();
  }

  static const _baseUrl = 'https://api.openai.com/v1';
  @override
  Future<void> testConnection() async {
    await _getJson('/models', timeout: remoteListTimeout);
  }

  @override
  Future<ProviderModelCatalog> loadModelCatalog() async {
    final json = await _getJson('/models', timeout: remoteListTimeout);
    final data = json['data'];
    return ProviderModelCatalog.openAi(
      data is List ? data.whereType<Map>() : const [],
    );
  }

  @override
  Future<String> summarize({
    required String systemPrompt,
    required String userPrompt,
    required String modelId,
    int? outputTokens,
    ProcessingSpeed speed = ProcessingSpeed.standard,
    RemoteCancellation? cancellation,
  }) async {
    if (!ProviderModelCapabilities.isOpenAiSummaryModel(modelId)) {
      throw const RemoteApiException(
        'The selected OpenAI model does not support text summaries.',
      );
    }
    final supported = supportsSpeed(
      RemoteStage.summary,
      RemoteProviderId.openai,
      modelId,
      speed,
    );
    if (speed == ProcessingSpeed.ultrafast && supported) {
      final result = await _postJson(
        '/responses',
        {
          'model': modelId,
          'service_tier': 'ultrafast',
          'store': false,
          'instructions': systemPrompt,
          'input': userPrompt,
          'max_output_tokens': ?outputTokens,
          if (outputTokens != null)
            'text': {
              'format': {'type': 'json_object'},
            },
        },
        textLength: userPrompt.length,
        timeout: remoteChatTimeout,
        cancellation: cancellation,
      );
      return _responseText(result);
    }
    final json = await _postJson(
      '/chat/completions',
      {
        'model': modelId,
        'store': false,
        if (speed == ProcessingSpeed.fast && supported) 'service_tier': 'fast',
        'max_completion_tokens': ?outputTokens,
        if (outputTokens != null) 'response_format': {'type': 'json_object'},
        'messages': [
          {'role': 'system', 'content': systemPrompt},
          {'role': 'user', 'content': userPrompt},
        ],
      },
      textLength: userPrompt.length,
      timeout: remoteChatTimeout,
      cancellation: cancellation,
    );
    return _messageText(json).trim();
  }

  @override
  Future<TranscriptionResult> transcribeAudio(
    AudioUpload file, {
    required String modelId,
    String? languageCode,
    RemoteCancellation? cancellation,
  }) async {
    if (ProviderModelCapabilities.usesOpenAiAudioChat(modelId)) {
      final length = await file.validate(
        maxBytes: maxInlineAudioBytes,
        cancellation: cancellation,
      );
      return _transcribeWithAudioChat(
        file,
        length: length,
        modelId: modelId,
        languageCode: languageCode,
        cancellation: cancellation,
      );
    }
    if (!ProviderModelCapabilities.usesOpenAiTranscriptionEndpoint(modelId)) {
      throw const RemoteApiException.unsupportedModel();
    }
    // Larger WAV imports may fit the endpoint once encoded. Never send an
    // oversized original if conversion is unavailable or not small enough.
    final length = await file.validate(cancellation: cancellation);
    final upload = await file.prepareLossless(
      length,
      FlacTarget.multipart,
      cancellation,
    );
    if (_closed) throw StateError('The OpenAI client is closed.');
    if (upload.length > maxOpenAiTranscriptionBytes) {
      throw const RemoteApiException.audioTooLarge();
    }
    return _transcribeWithAudioEndpoint(
      upload.audio,
      length: upload.length,
      modelId: modelId,
      languageCode: languageCode,
      cancellation: cancellation,
    );
  }

  void _addTranscriptionHints(
    http.MultipartRequest request,
    String model,
    AudioUpload file,
    String? language,
  ) {
    final words = file.speech.words;
    final hints = TranscriptionHints(language);
    final languages = hints.languages;
    final multiple = TranscriptionHints.supportsKeywords(model);
    if (languages.isNotEmpty) {
      request.fields[multiple ? 'languages[]' : 'language'] = languages.first;
      // Multipart fields are a map. Additional values need repeated parts.
      if (multiple) {
        for (final code in languages.skip(1)) {
          request.files.add(http.MultipartFile.fromString('languages[]', code));
        }
      }
    }
    if (multiple) {
      for (final word in words) {
        request.files.add(http.MultipartFile.fromString('keywords[]', word));
      }
    }
    final prompt = hints.openAiPrompt(
      model,
      words,
      cleanup: file.cleanup,
      format: file.recognitionFormat,
    );
    if (prompt != null) request.fields['prompt'] = prompt;
  }

  Future<TranscriptionResult> _transcribeWithAudioEndpoint(
    AudioUpload file, {
    required int length,
    required String modelId,
    String? languageCode,
    RemoteCancellation? cancellation,
  }) async {
    final request =
        http.MultipartRequest(
            'POST',
            Uri.parse('$_baseUrl/audio/transcriptions'),
          )
          ..followRedirects = false
          ..headers['Authorization'] = 'Bearer $apiKey'
          ..fields['model'] = modelId
          ..fields['response_format'] = 'json';
    if (RegExp(r'(?:^|[._-])diarize(?:$|[._-])').hasMatch(modelId)) {
      request.fields['chunking_strategy'] = 'auto';
    }
    _addTranscriptionHints(request, modelId, file, languageCode);
    cancellation?.throwIfCancelled();
    final extension = p.extension(file.path).toLowerCase();
    final contentType = extension == '.opus'
        ? 'audio/ogg'
        : audioMimeType(file.path);
    final uploadExtension = switch (contentType) {
      'application/octet-stream' => '',
      _ when extension == '.opus' => '.ogg',
      _ => extension,
    };
    request.files.add(
      http.MultipartFile(
        'file',
        file.openRead(length),
        length,
        filename: 'audio$uploadExtension',
        contentType: http.MediaType.parse(contentType),
      ),
    );

    final response = await sendRemoteRequest(
      _http,
      request,
      timeout: remoteTranscribeTimeout,
      cancellation: cancellation,
    );
    validateRemoteResponse(
      response: response,
      errorLabel: 'OpenAI transcription error',
      secret: apiKey,
      preferScalarError: true,
    );
    final json = await decodeRemoteJsonObject(
      response.bodyBytes,
      'OpenAI transcription response',
    );
    final text = json['text'];
    if (text is! String) {
      throw const RemoteApiException('Missing transcription.');
    }
    return _transcriptionResult(text);
  }

  Future<TranscriptionResult> _transcribeWithAudioChat(
    AudioUpload file, {
    required int length,
    required String modelId,
    String? languageCode,
    RemoteCancellation? cancellation,
  }) async {
    final format = _inlineAudioFormat(file.path);
    if (format == null) {
      throw const RemoteApiException(
        'This OpenAI multimodal model requires WAV or MP3 audio.',
        issue: RemoteIssue.wavOrMp3Required,
      );
    }
    cancellation?.throwIfCancelled();
    final request = InlineAudioRequest(
      Uri.parse('$_baseUrl/chat/completions'),
      file,
      length,
      {
        'model': modelId,
        'store': false,
        'modalities': ['text'],
        'messages': [
          {
            'role': 'user',
            'content': [
              {
                'type': 'text',
                'text': buildTranscriptionPrompt(languageCode, file),
              },
              {
                'type': 'input_audio',
                'input_audio': {'format': format, 'data': ''},
              },
            ],
          },
        ],
      },
    )..headers['Authorization'] = 'Bearer $apiKey';
    final json = await _requestJson(
      request,
      remoteTranscribeTimeout,
      cancellation: cancellation,
    );
    if (json case {
      'choices': [{'message': {'content': final String text}}, ...],
    }) {
      return _transcriptionResult(text);
    }
    throw const RemoteApiException('Missing transcription.');
  }

  TranscriptionResult _transcriptionResult(String rawText) {
    final text = rawText.trim();
    if (text.isEmpty) {
      throw const EmptyTranscriptException(
        'OpenAI returned an empty transcription.',
      );
    }
    return TranscriptionResult(
      text: text,
      segments: [TranscriptLine(text: text)],
    );
  }

  String _responseText(Map<String, dynamic> response) {
    if (response case {'status': 'completed', 'output': final List items}) {
      final parts = <String>[
        for (final item in items)
          if (item case {'type': 'message', 'content': final List content})
            for (final part in content)
              if (part case {'type': 'output_text', 'text': final String value})
                value,
      ];
      final text = parts.join().trim();
      if (text.isNotEmpty) return text;
    }
    throw const RemoteApiException('OpenAI returned an incomplete response.');
  }

  String _messageText(Map<String, dynamic> json) {
    final choices = json['choices'];
    if (choices is! List || choices.isEmpty || choices.first is! Map) return '';
    final message = (choices.first as Map)['message'];
    return message is Map ? (message['content'] as String? ?? '') : '';
  }

  String? _inlineAudioFormat(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.wav')) return 'wav';
    if (lower.endsWith('.mp3')) return 'mp3';
    return null;
  }

  Future<Map<String, dynamic>> _getJson(
    String path, {
    required Duration timeout,
  }) async {
    return _requestJson(
      http.Request('GET', Uri.parse('$_baseUrl$path'))
        ..headers['Authorization'] = 'Bearer $apiKey',
      timeout,
    );
  }

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> payload, {
    required int textLength,
    required Duration timeout,
    RemoteCancellation? cancellation,
  }) async {
    final request = await jsonPostRequest(
      Uri.parse('$_baseUrl$path'),
      payload,
      textLength: textLength,
    );
    request.headers['Authorization'] = 'Bearer $apiKey';
    return _requestJson(request, timeout, cancellation: cancellation);
  }

  Future<Map<String, dynamic>> _requestJson(
    http.BaseRequest request,
    Duration timeout, {
    RemoteCancellation? cancellation,
  }) async {
    final response = await sendRemoteRequest(
      _http,
      request..followRedirects = false,
      timeout: timeout,
      cancellation: cancellation,
    );
    validateRemoteResponse(
      response: response,
      errorLabel: 'OpenAI error',
      secret: apiKey,
      preferScalarError: true,
    );
    return decodeRemoteJsonObject(response.bodyBytes, 'OpenAI response');
  }
}
