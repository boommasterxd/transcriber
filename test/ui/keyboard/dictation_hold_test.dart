import 'dart:ui' show SemanticsAction;

import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:transcriber/core/l10n/app_strings.dart';
import 'package:transcriber/core/theme/app_accent.dart';
import 'package:transcriber/core/theme/app_theme.dart';
import 'package:transcriber/data/models/app_settings.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/data/models/speech_preferences.dart';
import 'package:transcriber/data/repositories/dictation_cache.dart';
import 'package:transcriber/data/repositories/settings_repository.dart';
import 'package:transcriber/state/dictation_controller.dart';
import 'package:transcriber/state/dictation_state.dart';
import 'package:transcriber/ui/keyboard/keyboard_screen.dart';
import 'package:transcriber/ui/keyboard/pill_surface.dart';
import 'package:transcriber/ui/widgets/recording_slide.dart';

import '../../state/dictation_test_support.dart';

class _Settings extends Fake implements SettingsRepository {
  @override
  final dictationCache = DictationCache(const FlutterSecureStorage());
  @override
  Future<AppSettings> load() async => AppSettings.initial();
  @override
  Future<String?> apiKey(RemoteProviderId provider) async => 'fixture';
  @override
  Future<SpeechPreferences> speechPreferences() async =>
      const SpeechPreferences();
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  testWidgets('Pill semantics pause, resume, and discard one recording', (
    tester,
  ) async {
    final platform = FakeDictationPlatform();
    final controller = await _mount(tester, platform, true);
    final strings = AppStrings.of(AppLanguage.de);

    tester.semantics.tap(
      find.semantics.byLabel(RegExp('^${RegExp.escape(strings.pillStart)},')),
    );
    await _settle(tester);
    await _performPillAction(
      tester,
      strings.keyboardRecording,
      strings.recPause,
    );
    expect(controller.state.phase, DictationPhase.paused);

    await _performPillAction(tester, strings.recPaused, strings.recResume);
    expect(controller.state.phase, DictationPhase.recording);

    final discard = controller.state.mode.streamsAudio
        ? strings.keyboardCancel
        : strings.discardRecording;
    await _performPillAction(tester, strings.keyboardRecording, discard);
    await _expectReady(tester, controller);
    expect(platform.commits, isEmpty);
    expect(platform.starts, hasLength(1));
    expect(platform.pauseCount, 1);
    expect(platform.resumeCount, 1);
  });

  for (final pill in [false, true]) {
    testWidgets(
      '${pill ? "Pill" : "Keyboard"} keeps the same dictation across slide and tap pauses',
      (tester) async {
        final platform = FakeDictationPlatform();
        final controller = await _mount(tester, platform, pill);
        final resume = find.byTooltip('Fortsetzen');
        final start = pill
            ? find.byIcon(Icons.mic_rounded)
            : find.text('Diktat starten');
        await _pause(tester, start);
        expect(controller.state.phase, DictationPhase.paused);
        await tester.tap(resume);
        await _settle(tester);
        expect(controller.state.phase, DictationPhase.recording);
        await tester.tap(find.byTooltip('Pause'));
        await _settle(tester);
        await _pause(tester, resume);
        expect(controller.state.phase, DictationPhase.paused);
        await tester.longPress(resume);
        await _settle(tester);
        await _expectReady(tester, controller);
        expect(platform.starts, hasLength(1));
        expect(platform.pauseCount, 3);
        expect(platform.resumeCount, 3);
      },
    );
  }
}

Future<void> _expectReady(
  WidgetTester tester,
  DictationController controller,
) async {
  await tester.runAsync(() => Future<void>.value());
  await _settle(tester);
  expect(controller.state.phase, DictationPhase.ready);
}

Future<void> _performPillAction(
  WidgetTester tester,
  String status,
  String action,
) async {
  final finder = find.semantics.byLabel(status);
  final data = finder.evaluate().single.getSemanticsData();
  final actionId = data.customSemanticsActionIds!.singleWhere(
    (id) => CustomSemanticsAction.getAction(id)?.label == action,
  );
  tester.semantics.performAction(
    finder,
    SemanticsAction.customAction,
    args: actionId,
  );
  await _settle(tester);
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 450));
  await tester.pump(const Duration(milliseconds: 350));
}

Future<void> _pause(WidgetTester tester, Finder start) async {
  final gesture = await tester.startGesture(tester.getCenter(start));
  await tester.pump(const Duration(milliseconds: 400));
  await _settle(tester);
  final pause = find.byType(SlidePauseTarget);
  await gesture.moveTo(tester.getCenter(pause));
  await gesture.up();
  await _settle(tester);
}

Future<DictationController> _mount(
  WidgetTester tester,
  FakeDictationPlatform platform,
  bool pill,
) async {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('app/dictation/pillWindow'),
    (call) async => call.method == 'anchor' ? [0.5, 0.5] : null,
  );
  final controller = DictationController(
    settingsRepository: _Settings(),
    platform: platform,
    appendConfirmed: pill,
    clientFactory: (_) => FakeLiveTranscriptionClient(),
  );
  addTearDown(platform.close);
  addTearDown(controller.dispose);
  await controller.initialize();
  final strings = AppStrings.of(AppLanguage.de);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(Brightness.dark, AppAccent.blue),
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: pill ? 328 : 390,
            height: pill ? 96 : 310,
            child: pill
                ? PillSurface(
                    controller: controller,
                    strings: strings,
                    openAppSettings: () {},
                  )
                : KeyboardScreen(controller: controller, strings: strings),
          ),
        ),
      ),
    ),
  );
  await _settle(tester);
  return controller;
}
