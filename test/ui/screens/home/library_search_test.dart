import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:transcriber/app.dart';
import 'package:transcriber/core/l10n/app_strings.dart';
import 'package:transcriber/data/models/app_settings.dart';
import 'package:transcriber/data/models/transcript_note.dart';
import 'package:transcriber/data/repositories/notes_repository.dart';

import '../../../support/app_test_fakes.dart';

void main() {
  for (final (layout, size) in [
    ('phone', const Size(400, 900)),
    ('tablet', const Size(1000, 900)),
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
      expect(editor, findsNothing);
      await tester.tap(find.byTooltip(strings.search));
      await tester.pumpAndSettle();
      final field = tester.widget<EditableText>(editor);
      await _search(tester, editor, 'project');
      expect(find.text('Project review'), findsOneWidget);
      expect(find.text('Design meeting'), findsNothing);
      expect(
        tester.widget<EditableText>(editor).focusNode,
        same(field.focusNode),
      );
      expect(field.focusNode.hasFocus, isTrue);

      await _search(tester, editor, 'no match');
      expect(find.text(strings.noResults), findsOneWidget);
      await tester.tap(find.text(strings.clearFilter));
      await tester.pumpAndSettle();
      expect(field.controller.text, isEmpty);
      expect(find.text('Design meeting'), findsOneWidget);

      await tester.enterText(editor, 'pending search');
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(editor, findsNothing);
      expect(find.text('Project review'), findsOneWidget);
      expect(find.text('Design meeting'), findsOneWidget);
    });
  }
}

Future<void> _search(WidgetTester tester, Finder editor, String text) async {
  await tester.enterText(editor, text);
  await tester.pump(const Duration(milliseconds: 180));
  await tester.pumpAndSettle();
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
