import '../../data/models/transcription_result.dart';
import '../remote/remote_cancellation.dart';

export '../../data/models/transcription_result.dart';

/// Transcribes an audio file to text through a cloud provider.
abstract interface class TranscriptionService {
  /// [languageCode] is the primary audio language hint or automatic detection.
  Future<TranscriptionResult> transcribe(
    String audioPath, {
    String? languageCode,
    RemoteCancellation? cancellation,
  });
}
