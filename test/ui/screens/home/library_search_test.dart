import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:transcriber/app.dart';
import 'package:transcriber/core/l10n/app_strings.dart';
import 'package:transcriber/data/models/app_settings.dart';
import 'package:transcriber/data/models/transcript_note.dart';
import 'package:transcriber/data/repositories/notes_repository.dart';

import '../../../support/app_test_fakes.dart';

void main() {
  for (final (layout, size, query) in [
    ('phone', const Size(400, 900), 'project'),
    ('tablet', const Size(1000, 900), 'no match'),
  ]) {
    testWidgets('library search keeps its editor across results on $layout', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final database = testDatabase();
      addTearDown(database.close);
      await NotesRepository(
        database,
      ).saveAll([_note('a', 'Project review'), _note('b', 'Design meeting')]);
      final settings = AppSettings.initial().copyWith(onboarded: true);
      final strings = AppStrings.of(settings.language);
      await tester.pumpWidget(
        appScope(
          database: database,
          settings: settings,
          child: const TranscriberApp(),
        ),
      );
      await tester.pumpAndSettle();

      final editor = find.byType(EditableText);
      await tester.tap(find.byTooltip(strings.search));
      await tester.pumpAndSettle();
      final focus = tester.widget<EditableText>(editor).focusNode;

      await tester.enterText(editor, query);
      await tester.pump(const Duration(milliseconds: 180));
      await tester.pumpAndSettle();
      expect(findTranscriptTitle('Design meeting'), findsNothing);
      expect(
        layout == 'phone'
            ? findTranscriptTitle('Project review')
            : find.text(strings.noResults),
        findsOneWidget,
      );
      expect(tester.widget<EditableText>(editor).focusNode, same(focus));
      expect(focus.hasFocus, isTrue);

      if (layout == 'tablet') {
        focus.unfocus();
        await tester.pump();
        await tester.tap(find.text(strings.clearFilter));
        await tester.pumpAndSettle();
        expect(focus.hasFocus, isTrue);
        expect(tester.widget<EditableText>(editor).controller.text, isEmpty);
      }

      await tester.enterText(editor, 'pending search');
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(editor, findsNothing);
      expect(findTranscriptTitle('Design meeting'), findsOneWidget);
    });
  }
}

TranscriptNote _note(String id, String title) => TranscriptNote(
  metadata: NoteMetadata(
    id: id,
    title: title,
    speaker: 'Test',
    source: NoteSource.file,
    durationSec: 1,
    createdAt: DateTime.utc(2026, 8, 28),
  ),
  origins: const NoteOrigins(
    asrIsLocal: false,
    summaryIsLocal: false,
    asrName: 'Test',
    asrSub: 'Test',
    llmName: 'Test',
    llmSub: 'Test',
  ),
  content: const NoteContent(gist: '', points: [], todos: [], transcript: []),
);
