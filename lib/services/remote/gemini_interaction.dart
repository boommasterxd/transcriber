import '../../data/models/processing_speed.dart';
import '../../data/models/remote_provider.dart';
import '../../data/models/transcript_note.dart';
import '../../data/models/transcription_result.dart';
import '../service_exceptions.dart';
import 'audio_upload.dart';
import 'provider_model_capabilities.dart';
import 'transcription_prompt.dart';

/// Both transport paths share generation settings and spelling hints.
Map<String, Object> geminiInteraction(
  AudioUpload file,
  String modelId,
  String? languageCode, {
  required String mimeType,
  String? fileUri,
}) {
  final nativeTranscription =
      ProviderModelCapabilities.usesGeminiNativeTranscription(modelId);
  return {
    'model': modelId,
    if (file.speech.speeds.forModel(
          RemoteStage.transcription,
          RemoteProviderId.google,
          modelId,
        ) ==
        ProcessingSpeed.fast)
      'service_tier': 'priority',
    'store': false,
    'input': [
      if (!nativeTranscription)
        {'type': 'text', 'text': buildTranscriptionPrompt(languageCode, file)},
      {
        'type': 'audio',
        if (fileUri != null) 'uri': fileUri else 'data': '',
        'mime_type': mimeType,
      },
    ],
    if (nativeTranscription)
      'generation_config': geminiTranscriptionConfig(languageCode, file),
  };
}

TranscriptionResult geminiTranscript(Map<String, dynamic> json) {
  if (json['status']?.toString().toLowerCase() != 'completed') {
    throw const RemoteApiException(
      'Gemini did not complete the transcription.',
    );
  }
  final steps = json['steps'];
  if (steps is! List) {
    throw const RemoteApiException('Gemini returned an invalid transcription.');
  }
  final buffer = StringBuffer();
  var receivedText = false;
  for (final step in steps.whereType<Map>()) {
    final content = step['content'];
    if (content is! List) continue;
    for (final item in content.whereType<Map>()) {
      if (item['type'] == 'text' && item['text'] is String) {
        receivedText = true;
        buffer.write(item['text']);
      }
    }
  }
  final result = buffer.toString().trim();
  if (receivedText && result.isEmpty) {
    throw const EmptyTranscriptException(
      'Gemini returned an empty transcription.',
    );
  }
  if (result.isEmpty) {
    throw const RemoteApiException('Gemini returned an empty transcription.');
  }
  return TranscriptionResult(
    text: result,
    segments: [TranscriptLine(text: result)],
  );
}
