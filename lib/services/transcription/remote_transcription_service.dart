import '../../data/models/speech_preferences.dart';
import '../audio/recording_tail.dart';
import '../remote/remote_api_client.dart';
import 'transcription_service.dart';

/// [TranscriptionService] backed by a cloud provider's ASR endpoint.
class RemoteTranscriptionService implements TranscriptionService {
  RemoteTranscriptionService(this.client, this.model, this.speech);
  final SpeechPreferences speech;

  final TranscriptionProviderClient client;
  final String model;

  @override
  Future<TranscriptionResult> transcribe(
    String audioPath, {
    String? languageCode,
    RemoteCancellation? cancellation,
    RecordingTail? tail,
  }) {
    return client.transcribeAudio(
      tail == null
          ? AudioUpload.file(audioPath, speech: speech)
          : AudioUpload.recordingTail(audioPath, tail, speech),
      languageCode: languageCode,
      modelId: model,
      cancellation: cancellation,
    );
  }
}
