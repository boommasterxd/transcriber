import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:transcriber/core/l10n/app_strings.dart';
import 'package:transcriber/core/theme/app_accent.dart';
import 'package:transcriber/core/theme/app_theme.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/data/models/transcript_note.dart';
import 'package:transcriber/services/processing/processing_profile.dart';
import 'package:transcriber/state/note_detail_provider.dart';
import 'package:transcriber/state/settings_controller.dart';
import 'package:transcriber/ui/screens/detail/transcript_detail_screen.dart';

void main() {
  late List<MethodCall> copies;
  final strings = AppStrings.of(AppLanguage.en);

  setUp(() {
    copies = [];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const clipboard = MethodChannel('app/clipboard');
    messenger.setMockMethodCallHandler(clipboard, (call) async {
      copies.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(clipboard, null));
  });

  testWidgets(
    'copy keeps the transcript literal and share exports the labelled note',
    (tester) => _checkNoteExport(tester, copies, strings),
  );

  testWidgets('empty legacy notes do not open the share sheet', _emptyExport);

  testWidgets('wide reader copies only the selected transcript excerpt', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1120, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final note = _note('A finished overview');
    await tester.pumpWidget(
      _app(note, TranscriptDetailScreen(noteId: note.id)),
    );
    await tester.pumpAndSettle();
    expect(find.text(note.gist), findsOneWidget);

    await _selectFirstWord(tester);
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();

    final call = copies.single;
    expect(call.method, 'setSensitiveText');
    expect(call.arguments, 'Sample');
  });

  testWidgets(
    'keyboard copy includes unmounted paragraphs after summary arrival',
    (tester) async {
      final preview = _note('');
      final note = preview.withOverview((
        gist: 'A finished overview',
        points: [],
        todos: [],
        model: 'gpt-test',
        provider: 'OpenAI',
      ));
      final finished = ValueNotifier(false);
      addTearDown(finished.dispose);
      await tester.pumpWidget(
        _app(
          note,
          ValueListenableBuilder(
            valueListenable: finished,
            builder: (_, ready, _) => TranscriptDetailScreen(
              noteId: note.id,
              initialNote: note,
              pending: ready
                  ? null
                  : (
                      note: preview,
                      awaitingAudio: false,
                      summary: const StageInfo(
                        name: 'gpt-test',
                        provider: RemoteProviderId.openai,
                      ),
                    ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _selectFirstWord(tester);
      finished.value = true;
      await tester.pumpAndSettle();

      expect(find.text(note.gist), findsNothing);
      expect(find.bySemanticsLabel(strings.overviewReady), findsOneWidget);
      expect(find.textContaining('Sample paragraph 99.'), findsNothing);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      final call = copies.single;
      expect(call.method, 'setSensitiveText');
      expect(call.arguments, note.fullTranscriptText);
    },
  );
}

List<MethodCall> _captureShares() {
  const channel = MethodChannel('dev.fluttercommunity.plus/share');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final shares = <MethodCall>[];
  messenger.setMockMethodCallHandler(channel, (call) async {
    shares.add(call);
    return 'example.receiver';
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  return shares;
}

Future<void> _emptyExport(WidgetTester tester) async {
  final shares = _captureShares();
  final strings = AppStrings.of(AppLanguage.en);
  final note = TranscriptNote.fromJson({
    'id': 'empty',
    'createdAt': '2026-01-01T10:00:00',
  });
  await tester.pumpWidget(_app(note, TranscriptDetailScreen(noteId: note.id)));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip(strings.actionShare));
  await tester.pumpAndSettle();
  expect(find.text(strings.shareFailed), findsOneWidget);
  expect(shares, isEmpty);
}

Future<void> _checkNoteExport(
  WidgetTester tester,
  List<MethodCall> copies,
  AppStrings strings,
) async {
  final shares = _captureShares();
  final note = TranscriptNote.fromJson({
    'id': 'export',
    'createdAt': '2026-01-01T10:00:00',
    'title': 'Team meeting',
    'titleIsAiGenerated': true,
    'gist': 'We meet on Wednesday.',
    'points': ['Room 2', ' ', 'Start at ten'],
    'todos': [
      {'text': 'Book the room', 'done': true},
      {'text': 'Bring drafts'},
    ],
    'transcript': [
      {'text': 'Meet on Wednesday.'},
      {'text': 'Bring *both* drafts.'},
    ],
  });
  await tester.pumpWidget(_app(note, TranscriptDetailScreen(noteId: note.id)));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip(strings.copyTranscript));
  await tester.pump();
  expect(copies.single.method, 'setSensitiveText');
  expect(copies.single.arguments, 'Meet on Wednesday.\nBring *both* drafts.');
  expect(shares, isEmpty);

  await tester.tap(find.byTooltip(strings.actionShare));
  await tester.pumpAndSettle();
  expect(shares.single.method, 'share');
  expect(shares.single.arguments, {
    'subject': strings.voiceNote,
    'text': r'''**Team meeting** (AI title)

**AI-generated summary**

We meet on Wednesday.

**AI-generated key points**

1. Room 2
2. Start at ten

**AI-generated tasks**

- [x] Book the room
- [ ] Bring drafts

**Transcript**

Meet on Wednesday.

Bring \*both\* drafts.''',
  });
  expect(copies, hasLength(1));
}

Future<void> _selectFirstWord(WidgetTester tester) async {
  final paragraph = find.textContaining('Sample paragraph 0.');
  await tester.longPressAt(tester.getTopLeft(paragraph) + const Offset(12, 12));
  await tester.pumpAndSettle();
  expect(find.text('Copy'), findsOneWidget);
}

Widget _app(TranscriptNote note, Widget reader) => ProviderScope(
  overrides: [
    stringsProvider.overrideWithValue(AppStrings.of(AppLanguage.en)),
    noteDetailProvider(note.id).overrideWith(() => _DetailFixture(note)),
  ],
  child: MaterialApp(
    theme: AppTheme.build(Brightness.light, AppAccent.violet),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: child!,
    ),
    home: reader,
  ),
);

TranscriptNote _note(String overview) => TranscriptNote.fromJson({
  'id': 'example',
  'title': 'Synthetic note',
  'createdAt': '2026-01-01T10:00:00',
  'gist': overview,
  'transcript': [
    for (var index = 0; index < 100; index++)
      {'text': 'Sample paragraph $index.'},
  ],
});

final class _DetailFixture extends NoteDetailController {
  _DetailFixture(this.note) : super(note.id);

  final TranscriptNote note;

  @override
  Future<TranscriptNote?> build() async => note;
}
