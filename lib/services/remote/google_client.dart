import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../data/catalog/remote_catalog.dart';
import '../../data/models/processing_speed.dart'
    show RemoteStage, supportsSpeed;
import '../../data/models/remote_provider.dart';
import '../../data/models/transcription_result.dart';
import '../audio/lossless_wave.dart';
import '../service_exceptions.dart';
import 'gemini_interaction.dart';
import 'gemini_upload_uri.dart';
import 'gemini_uploaded_file_cleanup.dart';
import 'inline_audio_request.dart';
import 'mime_utils.dart';
import 'model_catalog_listing.dart';
import 'provider_model_capabilities.dart';
import 'remote_api_client.dart';
import 'remote_http.dart';

/// Direct REST client for Gemini generation, files, and interactions APIs.
class GoogleClient
    with ModelCatalogListing, TranscriptionProviderClient
    implements RemoteProviderClient {
  GoogleClient({
    required this.apiKey,
    http.Client? httpClient,
    this.pollInterval = const Duration(seconds: 2),
    this.pollTimeout = const Duration(seconds: 30),
  }) : _http = httpClient ?? http.Client(),
       _ownsHttp = httpClient == null;

  final String apiKey;
  final http.Client _http;
  final bool _ownsHttp;
  late final _fileCleanup = GeminiUploadedFileCleanup(_http);
  bool _closed = false;
  final Duration pollInterval;
  final Duration pollTimeout;

  @override
  void close() {
    if (_closed) return;
    _closed = true;
    if (_ownsHttp) _fileCleanup.closeWhenIdle();
  }

  static const _apiHost = 'generativelanguage.googleapis.com';
  static const _baseUrl = 'https://$_apiHost/v1beta';
  static const _uploadUrl = 'https://$_apiHost/upload/v1beta/files';
  static const _modelPageSize = 1000;
  static const _maxModelPages = 10;
  @override
  Future<void> testConnection() async {
    await _getJson('/models?pageSize=1', timeout: remoteListTimeout);
  }

  @override
  Future<ProviderModelCatalog> loadModelCatalog() =>
      ProviderModelCatalog.loadGooglePages(_modelCatalogPages());

  @override
  Future<String> summarize({
    required String systemPrompt,
    required String userPrompt,
    required String modelId,
    int? outputTokens,
    ProcessingSpeed speed = ProcessingSpeed.standard,
    RemoteCancellation? cancellation,
  }) async {
    if (!ProviderModelCapabilities.isGeminiSummaryModel(modelId, const {
      'generateContent',
    })) {
      throw const RemoteApiException(
        'The selected Gemini model does not support text summaries.',
      );
    }
    final json = await _postJson(
      '/models/$modelId:generateContent',
      {
        'store': false,
        if (speed == ProcessingSpeed.fast &&
            supportsSpeed(
              RemoteStage.summary,
              RemoteProviderId.google,
              modelId,
              speed,
            ))
          'service_tier': 'priority',
        'systemInstruction': {
          'parts': [
            {'text': systemPrompt},
          ],
        },
        'contents': [
          {
            'role': 'user',
            'parts': [
              {'text': userPrompt},
            ],
          },
        ],
        'generationConfig': {
          'responseMimeType': 'application/json',
          'maxOutputTokens': outputTokens ?? 1024,
          if (_supportsThinkingLevel(modelId))
            'thinkingConfig': {'thinkingLevel': 'LOW'},
        },
      },
      textLength: userPrompt.length,
      timeout: remoteChatTimeout,
      cancellation: cancellation,
    );
    final candidates = json['candidates'];
    if (candidates is List &&
        candidates.isNotEmpty &&
        candidates.first is Map &&
        (candidates.first as Map)['finishReason'] == 'MAX_TOKENS') {
      throw const RemoteApiException(
        'Gemini summary exceeded its response token limit.',
      );
    }
    return _candidateText(json);
  }

  @override
  Future<TranscriptionResult> transcribeAudio(
    AudioUpload file, {
    required String modelId,
    String? languageCode,
    RemoteCancellation? cancellation,
  }) async {
    if (!ProviderModelCapabilities.isGeminiTranscriptionModel(modelId, const {
      'generateContent',
    })) {
      throw const RemoteApiException(
        'The selected Gemini model does not support audio transcription.',
      );
    }

    final length = await file.validate(cancellation: cancellation);
    cancellation?.throwIfCancelled();
    if (_closed) throw StateError('The Gemini client is closed.');
    // Four MiB remains below the total inline limit even after Base64.
    final flac = await file.lossless(length);
    cancellation?.throwIfCancelled();
    if (_closed) throw StateError('The Gemini client is closed.');
    if (flac != null && flac.length <= losslessInlineLimit) {
      return _interact(
        AudioUpload.lossless(flac, file),
        flac.length,
        modelId,
        languageCode,
        cancellation,
      );
    }
    if (length <= losslessInlineLimit) {
      return _interact(file, length, modelId, languageCode, cancellation);
    }
    _fileCleanup.reserve();
    String? uploadedName;
    try {
      final uploaded = await _uploadFile(file, length, cancellation);
      uploadedName = uploaded.name;
      if (uploaded.uri.isEmpty) {
        throw const RemoteApiException('Gemini returned an incomplete file.');
      }
      await _waitUntilActive(uploaded.name, uploaded.state, cancellation);
      return await _interact(
        file,
        length,
        modelId,
        languageCode,
        cancellation,
        uploaded,
      );
    } finally {
      _fileCleanup.finish(_deleteRequest(uploadedName));
    }
  }

  Future<TranscriptionResult> _interact(
    AudioUpload file,
    int length,
    String modelId,
    String? languageCode,
    RemoteCancellation? cancellation, [
    _GeminiFile? uploaded,
  ]) async {
    final payload = geminiInteraction(
      file,
      modelId,
      languageCode,
      mimeType: uploaded?.mimeType ?? audioMimeType(file.path),
      fileUri: uploaded?.uri,
    );
    final uri = Uri.parse('$_baseUrl/interactions');
    final request = uploaded == null
        ? InlineAudioRequest(uri, file, length, payload)
        : await jsonPostRequest(uri, payload);
    final json = await _requestJson(
      request,
      remoteTranscribeTimeout,
      cancellation,
    );
    return geminiTranscript(json);
  }

  Stream<Iterable<Map>> _modelCatalogPages() async* {
    final seenTokens = <String>{};
    String? pageToken;
    for (var page = 0; page < _maxModelPages; page++) {
      final query = <String, String>{'pageSize': '$_modelPageSize'};
      if (pageToken != null) query['pageToken'] = pageToken;
      final path = Uri(path: '/models', queryParameters: query).toString();
      final json = await _getJson(path, timeout: remoteListTimeout);
      final pageModels = json['models'];
      if (pageModels is List) yield pageModels.whereType<Map>();

      final next = json['nextPageToken'];
      if (next == null || next == '') return;
      if (next is! String || next.length > 2048 || !seenTokens.add(next)) {
        throw const RemoteApiException(
          'Gemini returned invalid model pagination.',
        );
      }
      pageToken = next;
    }
    throw const RemoteApiException('Gemini returned too many model pages.');
  }

  Future<_GeminiFile> _uploadFile(
    AudioUpload file,
    int length,
    RemoteCancellation? cancellation,
  ) async {
    final mimeType = audioMimeType(file.path);
    final start = http.Request('POST', Uri.parse(_uploadUrl))
      ..headers.addAll({
        'x-goog-api-key': apiKey,
        'X-Goog-Upload-Protocol': 'resumable',
        'X-Goog-Upload-Command': 'start',
        'X-Goog-Upload-Header-Content-Length': '$length',
        'X-Goog-Upload-Header-Content-Type': mimeType,
        'Content-Type': 'application/json',
      })
      ..body = jsonEncode({
        'file': {'display_name': 'transcriber-audio'},
      });
    final startResponse = await _send(
      start,
      timeout: remoteTranscribeTimeout,
      cancellation: cancellation,
    );
    validateRemoteResponse(
      response: startResponse,
      errorLabel: 'Gemini upload error',
      secret: apiKey,
    );
    final uploadUri = _header(startResponse.headers, 'x-goog-upload-url');
    if (uploadUri == null || uploadUri.isEmpty) {
      throw const RemoteApiException('Gemini did not return an upload URL.');
    }

    final upload =
        _AudioUploadRequest(
            validateGeminiUploadUri(uploadUri, _apiHost, apiKey),
            file.openRead(length),
          )
          ..headers.addAll({
            'X-Goog-Upload-Offset': '0',
            'X-Goog-Upload-Command': 'upload, finalize',
            'Content-Type': mimeType,
          })
          ..contentLength = length;
    final response = await _sendFileBytes(upload, cancellation);
    final json = await decodeRemoteJsonObject(
      response.bodyBytes,
      'Gemini upload response',
    );
    final rawFile = json['file'];
    if (rawFile is! Map) {
      throw const RemoteApiException('Gemini returned no uploaded file.');
    }
    final name = rawFile['name']?.toString() ?? '';
    final uri = rawFile['uri']?.toString() ?? '';
    if (!_isSafeFileName(name)) {
      throw const RemoteApiException('Gemini returned an incomplete file.');
    }
    return _GeminiFile(
      name: name,
      uri: uri,
      mimeType: rawFile['mimeType']?.toString() ?? mimeType,
      state: rawFile['state']?.toString(),
    );
  }

  Future<http.Response> _sendFileBytes(
    _AudioUploadRequest upload,
    RemoteCancellation? cancellation,
  ) async {
    try {
      final response = await _send(
        upload,
        timeout: remoteTranscribeTimeout,
        cancellation: cancellation,
      );
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return response;
      }
      throw RemoteApiException(
        'Gemini upload error (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    } on http.ClientException {
      throw const RemoteApiException('Gemini could not upload the audio file.');
    }
  }

  Future<void> _waitUntilActive(
    String name,
    String? initialState,
    RemoteCancellation? cancellation,
  ) async {
    var state = initialState ?? 'PROCESSING';
    final stopwatch = Stopwatch()..start();
    // The upload can be ready almost immediately. Spend at most one extra
    // status read near the start, then retain the normal two-second cadence.
    var probes = 0;
    while (state == 'PROCESSING') {
      var remaining = _remainingPollTime(stopwatch);
      final interval = switch (probes++) {
        0 => pollInterval ~/ 16,
        1 => pollInterval ~/ 4,
        2 => pollInterval ~/ 2,
        _ => pollInterval,
      };
      await waitForRemotePoll(
        interval < remaining ? interval : remaining,
        cancellation,
      );
      remaining = _remainingPollTime(stopwatch);
      final json = await _getJson(
        '/$name',
        timeout: remaining,
        cancellation: cancellation,
      );
      _remainingPollTime(stopwatch);
      final wrapped = json['file'];
      state =
          json['state']?.toString() ??
          (wrapped is Map ? wrapped['state']?.toString() : null) ??
          '';
    }
    if (state == 'FAILED') {
      throw const RemoteApiException(
        'Gemini could not process the audio file.',
      );
    }
    if (state != 'ACTIVE') {
      throw const RemoteApiException('Gemini returned an invalid file state.');
    }
  }

  Duration _remainingPollTime(Stopwatch stopwatch) {
    final remaining = pollTimeout - stopwatch.elapsed;
    if (remaining <= Duration.zero) {
      throw const RemoteApiException('Gemini file processing timed out.');
    }
    return remaining;
  }

  http.Request? _deleteRequest(String? name) => name == null
      ? null
      : (http.Request('DELETE', Uri.parse('$_baseUrl/$name'))
          ..followRedirects = false
          ..headers['x-goog-api-key'] = apiKey);

  Future<Map<String, dynamic>> _getJson(
    String path, {
    required Duration timeout,
    RemoteCancellation? cancellation,
  }) async {
    return _requestJson(
      http.Request('GET', Uri.parse('$_baseUrl$path')),
      timeout,
      cancellation,
    );
  }

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> payload, {
    required int textLength,
    required Duration timeout,
    RemoteCancellation? cancellation,
  }) async {
    return _requestJson(
      await jsonPostRequest(
        Uri.parse('$_baseUrl$path'),
        payload,
        textLength: textLength,
      ),
      timeout,
      cancellation,
    );
  }

  Future<Map<String, dynamic>> _requestJson(
    http.BaseRequest request,
    Duration timeout,
    RemoteCancellation? cancellation,
  ) async {
    request.headers['x-goog-api-key'] = apiKey;
    final response = await _send(
      request,
      timeout: timeout,
      cancellation: cancellation,
    );
    validateRemoteResponse(
      response: response,
      errorLabel: 'Gemini error',
      secret: apiKey,
    );
    return decodeRemoteJsonObject(response.bodyBytes, 'Gemini response');
  }

  Future<http.Response> _send(
    http.BaseRequest request, {
    required Duration timeout,
    RemoteCancellation? cancellation,
  }) => sendRemoteRequest(
    _http,
    request..followRedirects = false,
    timeout: timeout,
    cancellation: cancellation,
  );

  String _candidateText(Map<String, dynamic> json) {
    final candidates = json['candidates'];
    if (candidates is! List || candidates.isEmpty) return '';
    final content = candidates.first is Map
        ? (candidates.first as Map)['content']
        : null;
    final parts = content is Map ? content['parts'] : null;
    if (parts is! List) return '';
    return parts
        .whereType<Map>()
        .map((part) => part['text'])
        .whereType<String>()
        .join()
        .trim();
  }

  String? _header(Map<String, String> headers, String name) {
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == name.toLowerCase()) return entry.value;
    }
    return null;
  }

  bool _isSafeFileName(String name) {
    return RegExp(r'^files/[A-Za-z0-9_-]+$').hasMatch(name);
  }

  bool _supportsThinkingLevel(String modelId) {
    if (modelId == RemoteCatalog.geminiHelium) return true;
    final match = RegExp(r'^gemini-(\d+)').firstMatch(modelId.toLowerCase());
    final major = match == null ? null : int.tryParse(match.group(1)!);
    return major != null && major >= 3;
  }
}

/// Forward transport cancellation to the original audio stream.
final class _AudioUploadRequest extends http.BaseRequest {
  _AudioUploadRequest(Uri uri, this.audio) : super('POST', uri);

  final Stream<List<int>> audio;

  @override
  http.ByteStream finalize() {
    super.finalize();
    return http.ByteStream(audio);
  }
}

final class _GeminiFile {
  const _GeminiFile({
    required this.name,
    required this.uri,
    required this.mimeType,
    this.state,
  });

  final String name;
  final String uri;
  final String mimeType;
  final String? state;
}
