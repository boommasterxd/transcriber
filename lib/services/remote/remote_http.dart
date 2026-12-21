import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../service_exceptions.dart';
import 'remote_audio_limits.dart';
import 'remote_cancellation.dart';
import 'remote_request_operation.dart';

export 'remote_audio_limits.dart' show maxRemoteAudioBytes;
export 'remote_cancellation.dart';

/// Network timeouts for cloud calls so a stalled request fails with a clear
/// error instead of hanging the processing UI forever.
const Duration remoteChatTimeout = Duration(seconds: 45);
const Duration remoteListTimeout = Duration(seconds: 25);
const Duration remoteTranscribeTimeout = Duration(seconds: 180);
const int maxRemoteResponseBytes = 4 * 1024 * 1024;

/// Validates a provider upload and returns its size for streaming requests.
Future<int> validateRemoteAudioFile(
  File file, {
  int maxBytes = maxRemoteAudioBytes,
  RemoteCancellation? cancellation,
}) async {
  cancellation?.throwIfCancelled();
  final stat = await file.stat();
  if (stat.type != FileSystemEntityType.file) {
    throw const RemoteApiException('The audio file could not be found.');
  }
  final length = stat.size;
  cancellation?.throwIfCancelled();
  if (length <= 0) {
    throw const RemoteApiException('The audio file is empty.');
  }
  if (length > maxBytes) {
    throw const RemoteApiException.audioTooLarge();
  }
  return length;
}

/// Sends a request and reads its complete response within one deadline.
///
/// Applying the timeout only to [http.Client.send] is insufficient because a
/// provider can return headers and then stall while streaming the body.
/// Injected clients must support [http.Abortable] to terminate their transport;
/// response consumption is cancelled independently of transport support.
Future<http.Response> sendRemoteRequest(
  http.Client client,
  http.BaseRequest request, {
  required Duration timeout,
  RemoteCancellation? cancellation,
}) => RemoteRequestOperation(
  client,
  request,
  maxRemoteResponseBytes,
).run(timeout, cancellation);

/// Validates a provider response while preserving its provider-specific label.
void validateRemoteResponse({
  required http.Response response,
  required String errorLabel,
  String? secret,
  bool preferScalarError = false,
}) {
  final statusCode = response.statusCode;
  if (statusCode >= 200 && statusCode < 300) return;
  throw RemoteApiException(
    '$errorLabel ($statusCode): '
    '${_remoteErrorMessage(response.bodyBytes, secret: secret, preferScalarError: preferScalarError)}',
    statusCode: statusCode,
  );
}

/// Extracts a provider error while preventing credentials from escaping.
String _remoteErrorMessage(
  Uint8List bytes, {
  String? secret,
  bool preferScalarError = false,
}) {
  try {
    if (bytes.length > 64 * 1024) return 'The provider returned an error.';
    final json = _decoder.convert(bytes) as Map<String, dynamic>;
    final error = json['error'];
    final message = error is Map
        ? error['message']?.toString()
        : (preferScalarError ? error?.toString() : null);
    return sanitizeRemoteErrorMessage(
      message ?? 'The provider returned an error.',
      secrets: [?secret],
    );
  } catch (_) {
    return 'The provider returned an invalid error response.';
  }
}

/// Bounds a diagnostic and removes credentials before display or persistence.
String sanitizeRemoteErrorMessage(
  String value, {
  Iterable<String> secrets = const [],
}) {
  var result = value.replaceAll(RegExp(r'\s+'), ' ').trim();
  for (final secret in secrets) {
    if (secret.isNotEmpty) {
      result = result.replaceAll(secret, '[REDACTED]');
    }
  }
  result = result.replaceAll(
    RegExp(
      r'(api[_-]?key|authorization|token|password)\s*[:=]\s*[^ ,;]+',
      caseSensitive: false,
    ),
    '[REDACTED]',
  );
  return result.length > 512 ? '${result.substring(0, 512)}...' : result;
}

// Normal requests avoid isolate startup. Large transcripts and catalogs are
// converted away from animation frames. Only payload data crosses the boundary.
const _workerThreshold = 128 * 1024;
final _decoder = utf8.decoder.fuse(json.decoder);
final _encoder = JsonUtf8Encoder();

Future<http.Request> jsonPostRequest(
  Uri url,
  Map<String, dynamic> payload, {
  int textLength = 0,
}) async {
  final bytes = textLength < _workerThreshold
      ? _encoder.convert(payload)
      : await Isolate.run(() => _encoder.convert(payload));
  return http.Request('POST', url)
    ..headers['Content-Type'] = 'application/json'
    ..bodyBytes = bytes;
}

/// Decode directly from the bounded bytes without an intermediate string.
Future<Map<String, dynamic>> decodeRemoteJsonObject(
  Uint8List bytes,
  String label,
) async {
  if (bytes.length < _workerThreshold) return _decode(bytes, label);
  return Isolate.run(() => _decode(bytes, label));
}

Map<String, dynamic> _decode(Uint8List bytes, String label) {
  try {
    final decoded = _decoder.convert(bytes);
    if (decoded is Map<String, dynamic>) return decoded;
  } catch (_) {
    // Never return parser errors containing provider data to the caller.
  }
  throw RemoteApiException('$label was invalid.');
}
