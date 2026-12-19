/// Base class for recoverable, user-facing service errors.
sealed class ServiceException implements Exception {
  const ServiceException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// A cloud provider returned an error or no API key is configured.
class RemoteApiException extends ServiceException {
  const RemoteApiException(super.message, {this.statusCode});
  final int? statusCode;
}

/// A completed request explicitly returned blank text.
class EmptyTranscriptException extends RemoteApiException {
  const EmptyTranscriptException(super.message, {this.live = false});
  final bool live;
}

/// No API key configured for the active provider.
class MissingApiKeyException extends ServiceException {
  const MissingApiKeyException(super.message);
}
