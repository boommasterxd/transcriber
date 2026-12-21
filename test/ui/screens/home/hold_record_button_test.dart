import 'dart:io';

import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:transcriber/core/l10n/app_strings.dart';
import 'package:transcriber/core/theme/app_theme.dart';
import 'package:transcriber/data/models/app_accent.dart';
import 'package:transcriber/data/models/app_settings.dart';
import 'package:transcriber/data/models/transcript_note.dart';
import 'package:transcriber/services/processing/processing_request.dart';
import 'package:transcriber/services/storage/audio_cache_manager.dart';
import 'package:transcriber/services/storage/storage_paths.dart';
import 'package:transcriber/state/processing_controller.dart';
import 'package:transcriber/state/providers.dart';
import 'package:transcriber/state/recording_controller.dart';
import 'package:transcriber/state/settings_controller.dart';
import 'package:transcriber/ui/screens/home/widgets/home_actions.dart';
import 'package:transcriber/ui/screens/record/record_screen.dart';
import 'package:transcriber/ui/widgets/recording_slide.dart';

import '../../../state/state_test_fakes.dart';
import '../../../support/app_test_fakes.dart';

const _platforms = TargetPlatformVariant(<TargetPlatform>{
  TargetPlatform.android,
  TargetPlatform.linux,
  TargetPlatform.windows,
});

void main() {
  _registerCaptureModeTests();
  _registerHoldRecoveryTests();
}

void _registerCaptureModeTests() {
  for (final heldStart in [false, true]) {
    testWidgets(
      'one take can switch modes after a ${heldStart ? "held" : "tapped"} start',
      (tester) async {
        final recorder = await _pumpRecorder(tester);
        final start = find.text('Aufnehmen');
        final resume = find.byTooltip('Fortsetzen');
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
        expect(find.byTooltip('Verwerfen'), findsOneWidget);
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
      variant: _platforms,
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
      expect(find.byTooltip('Verwerfen'), findsNothing);
      expect(scope.read(recordingControllerProvider).active, isTrue);
      await gesture.moveBy(const Offset(-40, -80));
      await gesture.up();
      await _expectTranscribed(tester, scope, recorder);
      expect(recorder.startCalls, 1);
      expect(scope.read(recordingControllerProvider).active, isFalse);
      expect(scope.read(recordingControllerProvider).path, isNull);
    },
    variant: _platforms,
  );

  testWidgets('a tapped recording waits for Transcribe', (tester) async {
    final recorder = await _pumpRecorder(tester);
    final target = find.text('Aufnehmen');
    final scope = ProviderScope.containerOf(tester.element(target));
    await tester.tap(target);
    await tester.idle();
    expect(
      recorder.startCalls,
      1,
      reason: 'Start before the first route frame',
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(scope.read(recordingControllerProvider).active, isTrue);
    expect(_capturedRuns(scope), isEmpty);
    await tester.tap(find.byTooltip('Verwerfen'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.text('Aufnahme verwerfen?'), findsOneWidget);
    await tester.tap(find.text('Abbrechen'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(scope.read(recordingControllerProvider).active, isTrue);
    await tester.tap(find.text('Transkribieren'));
    await _expectTranscribed(tester, scope, recorder);
  });
}

void _registerHoldRecoveryTests() {
  testWidgets('a hold without permission waits for explicit access', (
    tester,
  ) async {
    final recorder = await _pumpRecorder(tester, microphoneGranted: false);
    final target = find.text('Aufnehmen');
    final scope = ProviderScope.containerOf(tester.element(target));
    await tester.longPress(target);
    await tester.pumpAndSettle();
    expect(recorder.startCalls, 0);
    expect(_capturedRuns(scope), isEmpty);

    await tester.tap(
      find.text(AppStrings.of(AppLanguage.de).keyboardMicEnable),
    );
    await tester.pump();
    expect(recorder.startCalls, 1);
    expect(scope.read(recordingControllerProvider).active, isTrue);
    expect(_capturedRuns(scope), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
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

  testWidgets('failed slide-to-pause stops and keeps the recording local', (
    tester,
  ) async {
    final recorder = await _pumpRecorder(tester);
    recorder.pauseFails = true;
    final target = find.text('Aufnehmen');
    final scope = ProviderScope.containerOf(tester.element(target));
    await _dragToPause(tester, target);
    final state = scope.read(recordingControllerProvider);
    expect(state.active, isFalse);
    expect(state.path, recorder.path);
    expect(find.byTooltip('Fortsetzen'), findsNothing);
    expect(_capturedRuns(scope), isEmpty);
    expect(recorder.stopCalls, 1);
    await tester.tap(find.text('Transkribieren'));
    await _expectTranscribed(tester, scope, recorder);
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

Future<_Recorder> _pumpRecorder(
  WidgetTester tester, {
  bool microphoneGranted = true,
}) async {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    const MethodChannel('com.llfbandit.record/messages'),
    (_) async => null,
  );
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  final root = Directory.systemTemp.createTempSync('recording_hold_test_');
  addTearDown(() => root.delete(recursive: true));
  final cache = AudioCacheManager(
    paths: Future.value(
      StoragePaths(
        supportRoot: Directory('${root.path}/support'),
        cacheRoot: Directory('${root.path}/cache'),
      ),
    ),
  );
  final path = await tester.runAsync(() async {
    final path = await cache.recordingDestination();
    await File(path).writeAsBytes([1, 2, 3, 4]);
    return path;
  });
  final recorder = _Recorder(cache, path!)..permission = microphoneGranted;
  messenger.setMockMethodCallHandler(
    const MethodChannel('flutter.baseflow.com/permissions/methods'),
    (call) async {
      if (call.method == 'requestPermissions') {
        recorder.permission = true;
        return {7: 1};
      }
      return recorder.permission ? 1 : 0;
    },
  );
  addTearDown(recorder.dispose);
  final database = createTestDatabase();
  addTearDown(database.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        settingsRepositoryProvider.overrideWithValue(
          FakeSettingsRepository(database),
        ),
        processingControllerProvider.overrideWith(_Capture.new),
        audioRecorderProvider.overrideWithValue(recorder),
        audioCacheManagerProvider.overrideWithValue(cache),
        settingsControllerProvider.overrideWith(
          () => TestSettingsController(
            AppSettings.initial(language: AppLanguage.de),
          ),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.build(Brightness.light, AppAccent.blue),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: AppTheme.dockWidth,
              child: CaptureDock(
                strings: AppStrings.of(AppLanguage.de),
                onPickFile: () async {},
              ),
            ),
          ),
        ),
      ),
    ),
  );
  return recorder;
}

class _Recorder extends FakeAudioRecorderService {
  _Recorder(super.cacheManager, this._path);

  final String _path;
  @override
  String get path => _path;
  bool pauseFails = false;
  int stopCalls = 0;

  @override
  Future<void> pause() async {
    if (pauseFails) throw StateError('Cannot pause');
  }

  @override
  Future<String?> stop() async {
    stopCalls++;
    return path;
  }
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
  _Recorder recorder,
) async {
  final runs = _capturedRuns(scope);
  for (var i = 0; i < 60 && runs.isEmpty; i++) {
    await tester.runAsync(() => Future<void>(() {}));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await tester.pump(const Duration(milliseconds: 500));
  expect(runs, hasLength(1));
  expect(runs.single.audio.path, recorder.path);
  expect(runs.single.source, NoteSource.recording);
  expect(recorder.stopCalls, 1);
  expect(find.byType(RecordScreen), findsNothing);
}

List<ProcessingInput> _capturedRuns(ProviderContainer scope) =>
    (scope.read(processingControllerProvider.notifier) as _Capture).runs;
