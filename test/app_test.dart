import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/app.dart';
import 'package:transcriber/core/l10n/app_strings.dart';
import 'package:transcriber/core/theme/app_icons.dart';
import 'package:transcriber/data/database/app_database.dart';
import 'package:transcriber/data/models/app_settings.dart';
import 'package:transcriber/data/models/audio_ownership.dart';
import 'package:transcriber/data/models/transcript_note.dart';
import 'package:transcriber/data/models/note_history.dart';
import 'package:transcriber/data/repositories/notes_repository.dart';
import 'package:transcriber/state/history_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:transcriber/ui/screens/detail/transcript_detail_screen.dart';
import 'package:transcriber/ui/screens/home/home_screen.dart';
import 'package:transcriber/ui/screens/home/widgets/history_scroll.dart';
import 'package:transcriber/ui/screens/onboarding/onboarding_screen.dart';

import 'support/app_test_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TestPermissionChannel permissions;

  setUp(() {
    permissions = TestPermissionChannel(granted: true);
    permissions.install();
  });

  tearDown(() => permissions.uninstall());

  _registerRevokedMicrophoneTest(() => permissions);
  _registerUndoAcrossRoutesTest();
  _registerResumeRefreshTest();
  _registerContinuousHistoryTests();
  _registerBoundedHistoryTest();
}

void _registerUndoAcrossRoutesTest() {
  testWidgets('undo restores consecutive deletions after leaving the reader', (
    tester,
  ) async {
    final database = testDatabase();
    final repository = NotesRepository(database);
    final note = _sharedNote();
    final settings = AppSettings.initial().copyWith(onboarded: true);
    final strings = AppStrings.of(settings.language);
    final other = _sharedNote(id: 'another', title: 'Second transcript');
    await repository.saveAll([note, other]);
    await _pumpApp(tester, settings, database: database);
    final title = findTranscriptTitle(note.title);
    Future<void> delete(Finder item) async {
      await tester.tap(item);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(AppIcons.trash2).hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, strings.delete));
      await tester.pumpAndSettle();
    }

    await delete(title);

    expect(find.byType(TranscriptDetailScreen), findsNothing);
    expect(title, findsNothing);
    expect(await repository.findById(note.id), isNull);
    await delete(findTranscriptTitle(other.title));
    expect(await repository.findById(other.id), isNull);
    expect(find.text(strings.notesDeleted(2)), findsOneWidget);
    expect(find.byIcon(AppIcons.undo2), findsOneWidget);
    await tester.tap(find.byTooltip(strings.undo));
    await tester.pumpAndSettle();

    expect(title, findsOneWidget);
    expect(await repository.findById(other.id), isNotNull);
    final restored = await repository.findById(note.id);
    expect(restored?.fullTranscriptText, note.fullTranscriptText);
  });
}

void _registerRevokedMicrophoneTest(
  TestPermissionChannel Function() currentPermissions,
) {
  testWidgets('revoked microphone access preserves access to existing notes', (
    tester,
  ) async {
    final database = testDatabase();
    await NotesRepository(database).saveAll([_sharedNote()]);
    await _pumpApp(
      tester,
      AppSettings.initial().copyWith(onboarded: true),
      textScale: 0.7,
      database: database,
    );
    expect(find.byType(HomeScreen), findsOneWidget);

    currentPermissions().granted = false;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();

    expect(find.byType(OnboardingScreen), findsNothing);
    await tester.tap(findTranscriptTitle('Shared WhatsApp audio'));
    await tester.pumpAndSettle();
    expect(find.byType(TranscriptDetailScreen), findsOneWidget);
  });
}

void _registerResumeRefreshTest() {
  testWidgets('resume reloads a note saved by the share entry point', (
    tester,
  ) async {
    final database = testDatabase();
    await _pumpApp(
      tester,
      AppSettings.initial().copyWith(onboarded: true),
      database: database,
      textScale: 0.7,
    );
    expect(findTranscriptTitle('Shared WhatsApp audio'), findsNothing);

    await NotesRepository(database).saveAll([_sharedNote()]);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();

    expect(findTranscriptTitle('Shared WhatsApp audio'), findsOneWidget);
  });
}

void _registerContinuousHistoryTests() {
  for (final (layout, size, fitsWithoutScrolling) in [
    ('phone', const Size(400, 900), false),
    ('tablet', const Size(1000, 900), false),
    // Fit all 52 rows including their transcript preview and timestamp.
    ('a tablet with a taller viewport', const Size(1000, 5200), true),
  ]) {
    testWidgets('history scrolls continuously on $layout', (tester) async {
      final database = testDatabase();
      await NotesRepository(database).saveAll([
        for (var index = 0; index < 52; index++)
          _sharedNote(id: 'note-$index', title: 'Sample $index', offset: index),
      ]);
      await _pumpApp(
        tester,
        AppSettings.initial().copyWith(onboarded: true),
        size: size,
        database: database,
      );
      await tester.pumpAndSettle();
      expect(find.text('52'), findsOneWidget);
      expect(findTranscriptTitle('Sample 51'), findsOneWidget);
      if (fitsWithoutScrolling) {
        expect(findTranscriptTitle('Sample 0').hitTestable(), findsOneWidget);
      } else {
        await _scrollThroughHistory(tester);
      }
    });
  }
}

Future<void> _scrollThroughHistory(WidgetTester tester) async {
  final scrollable = _historyScrollable();
  for (final (title, delta) in [('Sample 0', 500.0), ('Sample 51', -500.0)]) {
    final note = findTranscriptTitle(title);
    await tester.scrollUntilVisible(note, delta, scrollable: scrollable);
    await tester.pumpAndSettle();
    expect(note.hitTestable(), findsOneWidget);
  }
}

Finder _historyScrollable() => find.descendant(
  of: find.byType(HistoryScroll),
  matching: find.byWidgetPredicate(
    (widget) =>
        widget is Scrollable && widget.axisDirection == AxisDirection.down,
  ),
);

void _registerBoundedHistoryTest() {
  testWidgets('history recovers both ends of a bounded window', (tester) async {
    final database = testDatabase();
    final notes = List.generate(
      253,
      (index) =>
          _sharedNote(id: 'note-$index', title: 'Sample $index', offset: index),
    );
    addTearDown(database.close);
    final repository = _FailPreviousOnce(database);
    await repository.saveAll(notes);
    await tester.pumpWidget(
      appScope(
        database: database,
        repository: repository,
        settings: AppSettings.initial().copyWith(onboarded: true),
        child: const TranscriberApp(),
      ),
    );
    await tester.pumpAndSettle();
    final scope = ProviderScope.containerOf(
      tester.element(find.byType(HistoryScroll)),
    );
    for (final (title, delta, offset) in [
      ('Sample 0', 550.0, 53),
      ('Sample 252', -550.0, 0),
    ]) {
      if (offset == 0) {
        tester.state<ScrollableState>(_historyScrollable()).position.jumpTo(0);
        await tester.pumpAndSettle();
        final retry = find.byIcon(AppIcons.refreshCw).hitTestable();
        expect(retry, findsOneWidget);
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(retry, findsNothing);
      }
      final note = findTranscriptTitle(title);
      await tester.scrollUntilVisible(
        note,
        delta,
        scrollable: _historyScrollable(),
        maxScrolls: 85,
      );
      await tester.pumpAndSettle();
      expect(note.hitTestable(), findsOneWidget);
      final feed = scope.read(historyControllerProvider).requireValue;
      expect(feed.entries, hasLength(200));
      expect(feed.offset, offset);
      expect(feed.totalCount, 253);
    }
  });
}

Future<void> _pumpApp(
  WidgetTester tester,
  AppSettings settings, {
  Size size = const Size(400, 900),
  double? textScale,
  AppDatabase? database,
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final appDatabase = database ?? testDatabase();
  addTearDown(appDatabase.close);
  const app = TranscriberApp();
  await tester.pumpWidget(
    appScope(
      database: appDatabase,
      settings: settings,
      child: textScale == null
          ? app
          : MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
              child: app,
            ),
    ),
  );
  await tester.pump();
}

TranscriptNote _sharedNote({
  String id = 'shared-note',
  String title = 'Shared WhatsApp audio',
  int offset = 0,
}) => TranscriptNote(
  metadata: NoteMetadata(
    id: id,
    title: title,
    speaker: 'Unknown',
    source: NoteSource.shared,
    durationSec: 2,
    createdAt: DateTime.utc(2026, 8, 28, 0, 0, offset),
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

class _FailPreviousOnce extends NotesRepository {
  _FailPreviousOnce(super.database);

  bool _failed = false;

  @override
  Future<HistoryPage> loadHistoryPage({
    String query = '',
    HistoryCursor? cursor,
    bool previous = false,
    int limit = 50,
  }) async {
    if (previous && !_failed) {
      _failed = true;
      throw StateError('Previous page unavailable');
    }
    return super.loadHistoryPage(
      query: query,
      cursor: cursor,
      previous: previous,
      limit: limit,
    );
  }
}
