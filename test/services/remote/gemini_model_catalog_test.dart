import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/services/remote/provider_model_catalog.dart';

void main() {
  test('offers Gemini Transcribe 1 only for file transcription', () async {
    final catalog = await ProviderModelCatalog.loadGooglePages(
      Stream.value([
        {
          'name': 'models/gemini-transcribe-1',
          'displayName': 'Gemini Transcribe 1',
          'supportedGenerationMethods': ['generateContent'],
        },
        {
          'name': 'models/gemini-transcribe-live-1',
          'displayName': 'Gemini Transcribe Live 1',
          'supportedGenerationMethods': ['bidiGenerateContent'],
        },
      ]),
    );

    final fileModel = catalog.modelsFor(forTranscription: true).single;
    expect(fileModel.id, 'gemini-transcribe-1');
    expect(fileModel.label, 'Gemini Transcribe 1');
    expect(catalog.modelsFor(forTranscription: false), isEmpty);
  });
}
