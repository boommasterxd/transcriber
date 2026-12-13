import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/app.dart';
import 'package:transcriber/data/database/app_database.dart';
import 'package:transcriber/data/models/app_settings.dart';
import 'package:transcriber/data/models/audio_ownership.dart';
import 'package:transcriber/data/models/transcript_note.dart';
import 'package:transcriber/data/repositories/notes_repository.dart';
import 'package:transcriber/ui/screens/detail/transcript_detail_screen.dart';
import 'package:transcriber/ui/screens/home/widgets/history_scroll.dart';

import 'support/app_test_fakes.dart';

void main() {
  testWidgets('a note shared while away opens on resume', (tester) async {
    final database = await _pumpApp(tester);
    final note = _sharedNote(0);
    expect(find.text(note.title), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await NotesRepository(database).saveAll([note]);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    await tester.tap(find.text(note.title));
    await tester.pumpAndSettle();
    expect(find.byType(TranscriptDetailScreen), findsOneWidget);
  });

  testWidgets('older notes remain reachable across history pages', (
    tester,
  ) async {
    await _pumpApp(tester, notes: List.generate(253, _sharedNote));
    await tester.pumpAndSettle();
    final scrollable = find.descendant(
      of: find.byType(HistoryScroll),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      ),
    );
    for (final (title, delta) in [
      ('Sample 0', 850.0),
      ('Sample 252', -850.0),
    ]) {
      final note = find.text(title);
      await tester.scrollUntilVisible(
        note,
        delta,
        scrollable: scrollable,
        maxScrolls: 85,
      );
      await tester.pumpAndSettle();
      expect(note.hitTestable(), findsOneWidget);
    }
  });
}

Future<AppDatabase> _pumpApp(
  WidgetTester tester, {
  List<TranscriptNote> notes = const [],
}) async {
  final database = testDatabase();
  addTearDown(database.close);
  if (notes.isNotEmpty) await NotesRepository(database).saveAll(notes);
  await tester.binding.setSurfaceSize(const Size(400, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    appScope(
      database: database,
      settings: AppSettings.initial().copyWith(onboarded: true),
      child: const TranscriberApp(),
    ),
  );
  await tester.pump();
  return database;
}

TranscriptNote _sharedNote(int index) => TranscriptNote(
  metadata: NoteMetadata(
    id: 'note-$index',
    title: 'Sample $index',
    speaker: 'Unknown',
    source: NoteSource.shared,
    durationSec: 2,
    createdAt: DateTime.utc(2026, 8, 28, 0, 0, index),
  ),
  origins: const NoteOrigins(
    asrIsLocal: false,
    summaryIsLocal: false,
    asrName: 'Gemini 3.5 Transcribe',
    asrSub: 'Google Gemini',
    llmName: 'Gemini 3.7 Flash',
    llmSub: 'Google Gemini',
  ),
  content: const NoteContent(
    gist: 'Shared note',
    points: [],
    todos: [],
    transcript: [TranscriptLine(text: 'Shared transcript')],
  ),
  audioOwnership: AudioOwnership.external,
);
