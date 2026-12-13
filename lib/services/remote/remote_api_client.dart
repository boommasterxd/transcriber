import '../../data/models/processing_speed.dart';
import '../../data/models/transcription_result.dart';
import 'audio_upload.dart';
import 'provider_model_catalog.dart';
import 'remote_cancellation.dart';
import 'remote_model_info.dart';

export '../../data/models/processing_speed.dart'
    show ProcessingSpeed, RemoteStage, maximumSpeed;
export 'audio_upload.dart';
export 'provider_model_catalog.dart';
export 'remote_cancellation.dart';
export 'remote_model_info.dart';

/// Provider boundary for audio transcription.
abstract mixin class TranscriptionProviderClient {
  Future<TranscriptionResult> transcribe(
    String audioPath, {
    required String modelId,
    String? languageCode,
    RemoteCancellation? cancellation,
  }) => transcribeAudio(
    AudioUpload.file(audioPath),
    modelId: modelId,
    languageCode: languageCode,
    cancellation: cancellation,
  );

  Future<TranscriptionResult> transcribeAudio(
    AudioUpload audio, {
    required String modelId,
    String? languageCode,
    RemoteCancellation? cancellation,
  });
}

/// Provider boundary for structured summaries and transcript edits.
abstract interface class SummaryProviderClient {
  Future<String> summarize({
    required String systemPrompt,
    required String userPrompt,
    required String modelId,
    int? outputTokens,
    ProcessingSpeed speed = ProcessingSpeed.standard,
    RemoteCancellation? cancellation,
  });
}

/// Provider boundary for validating a BYOK credential.
abstract interface class ProviderCredentialClient {
  Future<void> testConnection();
}

/// Provider boundary for the model picker in settings.
abstract interface class ModelCatalogClient {
  Future<ProviderModelCatalog> loadModelCatalog();

  Future<List<RemoteModelInfo>> listModels({required bool forTranscription});
}

/// Convenience composition used by the provider factory and settings UI.
abstract interface class RemoteProviderClient
    implements
        TranscriptionProviderClient,
        SummaryProviderClient,
        ProviderCredentialClient,
        ModelCatalogClient {
  /// Releases client-owned resources. Injected transports remain caller-owned.
  void close();
}
