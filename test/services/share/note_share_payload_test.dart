import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/core/l10n/app_strings.dart';
import 'package:transcriber/data/models/transcript_note.dart';
import 'package:transcriber/services/share/note_share_payload.dart';

void main() {
  final strings = AppStrings.of(AppLanguage.de);

  test('failed summaries never share stale content or diagnostics', () {
    final note = _note({
      'summaryError': 'Provider diagnostic',
      'gist': 'Stale summary',
      'points': ['Stale point'],
      'todos': [
        {'text': 'Stale task'},
      ],
      'audioPath': '/audio/internal.wav',
    });
    expect(
      noteShareText(note, strings),
      '**Entwurf**\n\n**Transkript**\n\nHallo!\n\nBis morgen.',
    );
  });

  test('a later overview keeps the original title and escapes markup', () {
    final note = _note({}).withOverview((
      gist: '',
      points: ['![Bild](https://example.invalid/bild)', '<img src=x>'],
      todos: [TodoItem(text: 'Plan\r\nprüfen')],
      model: 'example-model',
      provider: 'example-provider',
    ));
    expect(noteShareText(note, strings), r'''**Entwurf**

**KI-Zusammenfassung**

**Kernpunkte**

1. !\[Bild\](https://example.invalid/bild)
2. \<img src=x\>

**To-Dos**

- [ ] Plan prüfen

**Transkript**

Hallo!

Bis morgen.''');
  });

  test('legacy summaries keep the unknown-origin label', () {
    final note = _note({'gist': 'Termin morgen.'});
    expect(
      noteShareText(note, strings),
      '**Entwurf**\n\n**Zusammenfassung (Herkunft unbekannt)**\n\n'
      'Termin morgen.\n\n**Transkript**\n\nHallo!\n\nBis morgen.',
    );
  });
}

TranscriptNote _note(Map<String, Object> values) => TranscriptNote.fromJson({
  'id': 'example',
  'createdAt': '2026-01-01T10:00:00',
  'title': 'Entwurf',
  'transcript': [
    {'text': 'Hallo!\r\n\r\nBis morgen.'},
  ],
  ...values,
});
