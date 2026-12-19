/// Language used for transcription. `auto` lets the ASR model detect it.
enum TranscriptionLanguage {
  auto('auto'),
  de('de'),
  en('en');

  const TranscriptionLanguage(this.code);
  final String code;

  // The retired bilingual preset used German as its primary language.
  static TranscriptionLanguage fromCode(String? code) => switch (code) {
    'de' || 'de+en' => de,
    'en' => en,
    _ => auto,
  };
}
