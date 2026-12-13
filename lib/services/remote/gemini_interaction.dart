import '../../data/models/transcript_note.dart';
import '../../data/models/transcription_result.dart';
import '../service_exceptions.dart';
import 'provider_model_capabilities.dart';
import 'transcription_prompt.dart';

Map<String, Object> geminiInteraction(
  String modelId,
  String? languageCode, {
  required String mimeType,
  required String fileUri,
}) {
  final nativeTranscription =
      ProviderModelCapabilities.usesGeminiNativeTranscription(modelId);
  final code = switch (languageCode) {
    'de' => 'de-DE',
    'en' => 'en-US',
    '' || 'auto' => null,
    _ => languageCode,
  };
  return {
    'model': modelId,
    'store': false,
    'input': [
      if (!nativeTranscription)
        {'type': 'text', 'text': buildTranscriptionPrompt(languageCode)},
      {'type': 'audio', 'uri': fileUri, 'mime_type': mimeType},
    ],
    if (nativeTranscription)
      'generation_config': {
        'transcription_config': {
          'mode': {'type': 'smart'},
          if (code != null) 'language_codes': [code],
        },
      },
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
  for (final step in steps.whereType<Map>()) {
    final content = step['content'];
    if (content is! List) continue;
    for (final item in content.whereType<Map>()) {
      if (item['type'] == 'text' && item['text'] is String) {
        buffer.write(item['text']);
      }
    }
  }
  final result = buffer.toString().trim();
  if (result.isEmpty) {
    throw const RemoteApiException('Gemini returned an empty transcription.');
  }
  return TranscriptionResult(
    text: result,
    segments: [TranscriptLine(text: result)],
  );
}
