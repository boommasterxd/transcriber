import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/data/models/transcript_note.dart';
import 'package:transcriber/services/processing/processing_request.dart';
import 'package:transcriber/services/service_exceptions.dart';
import 'package:transcriber/services/storage/managed_audio_file.dart';
import 'package:transcriber/state/processing_controller.dart';
import 'package:transcriber/ui/screens/detail/widgets/detail_audio_player.dart';
import 'package:transcriber/ui/screens/settings/settings_screen.dart';
import 'package:transcriber/ui/screens/share/share_overlay_sheet.dart';

import '../../../support/app_test_fakes.dart';
import 'share_test_support.dart';

void main() {
  for (final action in ['back', 'swipe', 'outside']) {
    testWidgets(
      'closing a shared transcript via $action discards it without saving',
      (tester) => _dismissSharedTranscript(tester, action),
    );
  }

  for (final retainAudio in [false, true]) {
    testWidgets(
      'touch during summary keeps the transcript anchored (retain audio: $retainAudio)',
      (tester) => _touchDuringFade(tester, retainAudio),
    );
  }

  testWidgets(
    'share starts once and a failed save can be retried without another upload',
    (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      var finished = false;
      final finishSummary = Completer<TranscriptNote>();
      final lines = List.generate(
        24,
        (index) => TranscriptLine(text: 'Transcript paragraph ${index + 1}'),
      );
      final controller = _FakeProcessingController(
        [
          const MissingApiKeyException('Provider key unavailable'),
          const RemoteApiException('Private provider detail', statusCode: 429),
          finishSummary.future,
        ],
        preview: shareTestNote(
          gist: '',
          points: [],
          todos: [],
          transcript: lines,
        ),
      );
      await tester.pumpWidget(
        _shareApp(
          createProcessing: () => controller,
          child: ShareSheetContent(
            audio: const ManagedAudioFile(
              path: '/audio/shared.m4a',
              ownership: AudioOwnership.temporary,
            ),
            onFinished: () => finished = true,
          ),
        ),
      );
      expect(controller.runCalls, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(controller.runCalls, 1);
      expect(controller.lastSave, isFalse);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(controller.runCalls, 1);

      await tester.tap(find.text(shareTestStrings.goToSettings));
      await tester.pumpAndSettle();

      expect(finished, isFalse);
      expect(controller.discardCalls, 0);
      expect(find.byType(SettingsScreen), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();

      await _retryAfterQuotaError(tester, controller);
      expect(controller.lastSave, isFalse);
      expect(finished, isFalse);
      await _finishWhileReading(tester, controller, finishSummary);

      await tester.tap(find.text(shareTestStrings.shSave));
      await tester.pumpAndSettle();
      expect(controller.commitCalls, 1);
      expect(finished, isFalse);
      expect(find.text(shareTestStrings.shareSaveFailed), findsOneWidget);
      expect(find.text('Recovered after connecting'), findsOneWidget);

      await tester.tap(find.text(shareTestStrings.shSave));
      await tester.pumpAndSettle();
      expect(controller.commitCalls, 2);
      expect(controller.runCalls, 3);
      expect(finished, isTrue);
    },
  );
}

Future<void> _retryAfterQuotaError(
  WidgetTester tester,
  _FakeProcessingController controller,
) async {
  expect(controller.runCalls, 2);
  expect(find.text(shareTestStrings.keyboardQuotaError), findsOneWidget);
  expect(find.textContaining('Private provider detail'), findsNothing);
  await tester.tap(find.text(shareTestStrings.retry));
  await tester.pumpAndSettle();
  expect(controller.runCalls, 3);
}

Future<void> _dismissSharedTranscript(
  WidgetTester tester,
  String action,
) async {
  final controller = _FakeProcessingController([
    Future.value(shareTestNote(gist: 'Summary')),
  ], preview: shareTestNote(gist: '', points: [], todos: []));
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpWidget(
    _shareApp(
      createProcessing: () => controller,
      child: Builder(
        builder: (context) => TextButton(
          onPressed: () => presentShareSheet(
            context: context,
            audio: const ManagedAudioFile(
              path: '/audio/preview.m4a',
              ownership: AudioOwnership.temporary,
            ),
          ),
          child: const Text('Preview'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Preview'));
  await tester.pumpAndSettle();
  expect(find.text(shareTestStrings.shSave), findsOneWidget);
  switch (action) {
    case 'swipe':
      await tester.fling(
        find.byType(CustomScrollView).first,
        const Offset(0, 170),
        1500,
      );
    case 'back':
      await tester.binding.handlePopRoute();
    case 'outside':
      await tester.tapAt(const Offset(8, 8));
  }
  await tester.pumpAndSettle();
  expect(find.byType(ShareSheetContent), findsNothing);
  expect(controller.discardCalls, 1);
  expect(controller.commitCalls, 0);
}

Future<void> _touchDuringFade(WidgetTester tester, bool retainAudio) async {
  final finishSummary = Completer<TranscriptNote>();
  final controller = _FakeProcessingController(
    [finishSummary.future],
    preview: shareTestNote(gist: '', points: [], todos: []),
    retainAudio: retainAudio,
  );
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpWidget(
    _shareApp(
      createProcessing: () => controller,
      child: ShareSheetContent(
        audio: const ManagedAudioFile(
          path: '/audio/shared.m4a',
          ownership: AudioOwnership.temporary,
        ),
        onFinished: () {},
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  final paragraph = find.text('Transcript line');
  final before = tester.getRect(paragraph);
  final player = find.byType(DetailAudioPlayer);
  expect(player, retainAudio ? findsOneWidget : findsNothing);
  if (retainAudio) {
    expect(tester.widget<DetailAudioPlayer>(player).audioPath, isNull);
  }
  final result = shareTestNote(gist: 'Finished overview');
  finishSummary.complete(
    retainAudio ? result.copyWith(audioPath: '/audio/shared.m4a') : result,
  );
  await tester.pump();
  expect(tester.getRect(paragraph), before);
  await tester.pump(const Duration(milliseconds: 40));
  expect(tester.getRect(paragraph), before);
  await tester.tap(paragraph);
  await tester.pumpAndSettle();
  expect(tester.getRect(paragraph), before);
  expect(find.text('Finished overview'), findsNothing);
  expect(find.bySemanticsLabel(shareTestStrings.overviewReady), findsOneWidget);
  await tester.tap(find.text(shareTestStrings.overview));
  await tester.pumpAndSettle();
  expect(find.text('Finished overview'), findsOneWidget);
  expect(controller.commitCalls, 0);
}

Future<void> _finishWhileReading(
  WidgetTester tester,
  _FakeProcessingController controller,
  Completer<TranscriptNote> finishSummary,
) async {
  final lines = controller.preview.transcript;
  final save = find.text(shareTestStrings.shSave);
  Finder paragraphText(TranscriptLine line) => find.byWidgetPredicate(
    (widget) => widget is Text && widget.data?.trim() == line.text,
  );
  expect(paragraphText(lines.first), findsOneWidget);
  expect(find.text(shareTestStrings.shSummarize), findsOneWidget);
  await tester.tap(save);
  expect(controller.commitCalls, 0);

  await tester.drag(find.byType(CustomScrollView), const Offset(0, -510));
  await tester.pumpAndSettle();
  final paragraph = lines
      .map(paragraphText)
      .firstWhere(
        (finder) =>
            finder.hitTestable().evaluate().isNotEmpty &&
            tester.getCenter(finder).dy > 160,
      );
  final before = tester.getCenter(paragraph).dy;
  finishSummary.complete(
    shareTestNote(gist: 'Recovered after connecting', transcript: lines),
  );
  await tester.pumpAndSettle();
  expect(tester.getCenter(paragraph).dy, closeTo(before, 1));
  expect(find.text('Recovered after connecting'), findsNothing);
  await tester.tap(find.text(shareTestStrings.overview));
  await tester.pumpAndSettle();
  expect(find.text('Recovered after connecting'), findsOneWidget);
}

Widget _shareApp({
  required Widget child,
  required _FakeProcessingController Function() createProcessing,
}) {
  final database = testDatabase();
  addTearDown(database.close);
  return appScope(
    database: database,
    settings: shareTestSettings(),
    child: ProviderScope(
      overrides: [processingControllerProvider.overrideWith(createProcessing)],
      child: MaterialApp(
        theme: shareTestTheme(),
        home: Scaffold(body: child),
      ),
    ),
  );
}

final class _FakeProcessingController extends ProcessingController {
  _FakeProcessingController(
    this._outcomes, {
    required this.preview,
    this.retainAudio = false,
  });

  final bool retainAudio;
  final List<Object> _outcomes;
  final TranscriptNote preview;
  Object? _owner;
  int runCalls = 0;
  int commitCalls = 0;
  int discardCalls = 0;
  bool? lastSave;

  @override
  ProcessingState build() => const ProcessingState();

  @override
  bool isOwnedBy(Object owner) => identical(owner, _owner);

  @override
  Future<void> run(
    ProcessingInput input, {
    String? fileName,
    bool save = true,
    Object? owner,
  }) async {
    runCalls++;
    lastSave = save;
    _owner = owner;
    final outcome = _outcomes.removeAt(0);
    if (outcome is Future<TranscriptNote>) {
      state = ProcessingState.summarizing(
        ProcessingState(
          settings: shareTestSettings().copyWith(autoDeleteAudio: !retainAudio),
        ),
        preview,
      );
      state = ProcessingState(result: await outcome);
    } else {
      state = ProcessingState(error: outcome);
    }
  }

  @override
  Future<void> commit() async {
    commitCalls++;
    if (commitCalls == 1) throw StateError('Local write failed');
  }

  @override
  Future<void> discardCurrent({Object? owner}) async {
    discardCalls++;
  }
}
