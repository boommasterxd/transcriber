/// Base class for recoverable, user-facing service errors.
sealed class ServiceException implements Exception {
  const ServiceException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Local checks and deadlines have no provider HTTP status.
enum RemoteIssue { audioTooLarge, wavOrMp3Required, modelUnavailable, timeout }

/// Keep diagnostic messages separate from what the processing UI displays.
class RemoteApiException extends ServiceException {
  const RemoteApiException(super.message, {this.statusCode, this.issue});

  const RemoteApiException.audioTooLarge()
    : this('The audio file is too large.', issue: RemoteIssue.audioTooLarge);

  const RemoteApiException.unsupportedModel()
    : this(
        'The model does not support audio transcription.',
        issue: RemoteIssue.modelUnavailable,
      );

  const RemoteApiException.timeout()
    : this('Request timed out.', issue: RemoteIssue.timeout);

  final int? statusCode;
  final RemoteIssue? issue;
}

/// Only for guidance built from the app's own localized strings.
final class ProcessingHint extends RemoteApiException {
  const ProcessingHint(super.message);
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
