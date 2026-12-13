import 'dart:io';

import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:transcriber/core/l10n/app_strings.dart';
import 'package:transcriber/core/theme/app_theme.dart';
import 'package:transcriber/data/models/app_accent.dart';
import 'package:transcriber/services/processing/processing_request.dart';
import 'package:transcriber/state/processing_controller.dart';
import 'package:transcriber/state/providers.dart';
import 'package:transcriber/state/recording_controller.dart';
import 'package:transcriber/state/settings_controller.dart';
import 'package:transcriber/ui/screens/home/widgets/hold_record_button.dart';
import 'package:transcriber/ui/screens/record/record_screen.dart';
import 'package:transcriber/ui/widgets/recording_slide.dart';

import '../../../state/state_test_fakes.dart';
import '../../../support/app_test_fakes.dart';

void main() {
  for (final heldStart in [false, true]) {
    testWidgets(
      'one take can switch modes after a ${heldStart ? "held" : "tapped"} start',
      (tester) async {
        final recorder = await _pumpRecorder(tester);
        final start = find.text('Aufnehmen');
        final resume = find.text('Fortsetzen');
        final scope = ProviderScope.containerOf(tester.element(start));
        RecordingState state() => scope.read(recordingControllerProvider);
        if (heldStart) {
          await _dragToPause(tester, start);
        } else {
          await tester.tap(start);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 600));
          await tester.tap(find.byTooltip('Pause'));
          await tester.pumpAndSettle();
        }
        expect(state().paused, isTrue);
        await _dragToPause(tester, resume);
        expect(state().paused, isTrue);
        await tester.tap(resume);
        await tester.pump(const Duration(milliseconds: 450));
        expect(state().paused, isFalse);
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.byTooltip('Pause'));
        await tester.pumpAndSettle();
        await tester.longPress(resume);
        await _expectTranscribed(tester, scope, recorder);
        expect(recorder.resumeCalls, 3);
        expect(recorder.startCalls, 1);
        expect(state().path, isNull);
        expect(state().active, isFalse);
      },
    );
  }

  testWidgets(
    'a hold shows the recorder before release and transcribes exactly once',
    (tester) async {
      final recorder = await _pumpRecorder(tester);
      final target = find.text('Aufnehmen');
      final scope = ProviderScope.containerOf(tester.element(target));
      final gesture = await tester.startGesture(tester.getCenter(target));
      await tester.pump(kLongPressTimeout);
      await tester.pump(const Duration(milliseconds: 300));
      final screen = find.byType(RecordScreen);
      expect(screen, findsOneWidget);
      expect(find.text('Zum Transkribieren loslassen'), findsOneWidget);
      expect(find.text('Transkribieren'), findsNothing);
      expect(scope.read(recordingControllerProvider).active, isTrue);
      await gesture.moveBy(const Offset(-40, -80));
      await gesture.up();
      await _expectTranscribed(tester, scope, recorder);
      expect(recorder.startCalls, 1);
      expect(scope.read(recordingControllerProvider).active, isFalse);
      expect(scope.read(recordingControllerProvider).path, isNull);
    },
  );

  testWidgets('a tapped recording waits for Transcribe', (tester) async {
    final recorder = await _pumpRecorder(tester);
    final target = find.text('Aufnehmen');
    final scope = ProviderScope.containerOf(tester.element(target));
    await tester.tap(target);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(scope.read(recordingControllerProvider).active, isTrue);
    await tester.tap(find.text('Transkribieren'));
    await _expectTranscribed(tester, scope, recorder);
  });

  testWidgets('a cancelled hold leaves no active microphone or review', (
    tester,
  ) async {
    final recorder = await _pumpRecorder(tester);
    final target = find.text('Aufnehmen');
    final gesture = await tester.startGesture(tester.getCenter(target));
    await tester.pump(kLongPressTimeout);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(RecordScreen), findsOneWidget);
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(recorder.cancelCalls, 1);
    expect(find.byType(RecordScreen), findsNothing);
    expect(target.hitTestable(), findsOneWidget);
  });
}

Future<void> _dragToPause(WidgetTester tester, Finder start) async {
  final gesture = await tester.startGesture(tester.getCenter(start));
  await tester.pump(kLongPressTimeout);
  await tester.pump(const Duration(milliseconds: 500));
  final row = tester.widget<HoldRecordingRow>(find.byType(HoldRecordingRow));
  await gesture.moveTo(tester.getCenter(find.byKey(row.slide.target)));
  await gesture.up();
  await tester.pumpAndSettle();
}

Future<FakeAudioRecorderService> _pumpRecorder(WidgetTester tester) async {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('flutter.baseflow.com/permissions/methods'),
        (_) async => 1,
      );
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('com.llfbandit.record/messages'),
        (_) async => null,
      );
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  final cache = testAudioCacheManager();
  final path = await tester.runAsync(() async {
    final path = await cache.recordingDestination();
    await File(path).writeAsBytes([1, 2, 3, 4]);
    return path;
  });
  final recorder = FakeAudioRecorderService(cache, path: path!);
  addTearDown(recorder.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        processingControllerProvider.overrideWith(_Capture.new),
        audioRecorderProvider.overrideWithValue(recorder),
        audioCacheManagerProvider.overrideWithValue(cache),
        settingsControllerProvider.overrideWith(TestSettingsController.new),
      ],
      child: MaterialApp(
        theme: AppTheme.build(Brightness.light, AppAccent.blue),
        home: Scaffold(
          body: Center(
            child: HoldRecordButton(strings: AppStrings.of(AppLanguage.de)),
          ),
        ),
      ),
    ),
  );
  return recorder;
}

class _Capture extends ProcessingController {
  final runs = <ProcessingInput>[];

  @override
  Future<void> run(
    ProcessingInput input, {
    String? fileName,
    bool save = true,
    Object? owner,
  }) async {
    runs.add(input);
  }
}

Future<void> _expectTranscribed(
  WidgetTester tester,
  ProviderContainer scope,
  FakeAudioRecorderService recorder,
) async {
  final capture = scope.read(processingControllerProvider.notifier) as _Capture;
  for (var i = 0; i < 60 && capture.runs.isEmpty; i++) {
    await tester.runAsync(() => Future<void>(() {}));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await tester.pump(const Duration(milliseconds: 500));
  expect(capture.runs, hasLength(1));
  expect(capture.runs.single.audio.path, recorder.path);
  expect(find.byType(RecordScreen), findsNothing);
}
