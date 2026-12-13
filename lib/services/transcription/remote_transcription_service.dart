import '../../data/models/speech_preferences.dart';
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
  }) {
    return client.transcribeAudio(
      AudioUpload.file(audioPath, speech: speech),
      languageCode: languageCode,
      modelId: model,
      cancellation: cancellation,
    );
  }
}
