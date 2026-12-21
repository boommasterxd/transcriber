import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transcriber/core/l10n/app_strings.dart';
import 'package:transcriber/data/models/app_settings.dart';
import 'package:transcriber/data/models/desktop_preferences.dart';
import 'package:transcriber/data/repositories/desktop_preferences_repository.dart';
import 'package:transcriber/services/desktop/desktop_host.dart';
import 'package:transcriber/state/app_shutdown.dart';
import 'package:transcriber/state/recording_controller.dart';
import 'package:transcriber/ui/desktop/desktop_gate.dart';
import 'package:transcriber/ui/desktop/desktop_routes.dart';
import 'package:transcriber/ui/screens/settings/widgets/desktop_shortcut.dart';
import 'package:transcriber/ui/screens/share/widgets/transcriber_app_shell.dart';

import '../../support/app_test_fakes.dart';

void main() {
  test(
    'desktop preferences upgrade without changing existing bindings',
    () async {
      SharedPreferences.setMockInitialValues({
        'desktop.actions.v1': ['CTRL+d', 'CTRL+s', '1', '0', '0'],
      });
      final repository = DesktopPreferencesRepository();
      final saved = await repository.load();
      expect(saved.dictate, 'CTRL+d');
      expect(saved.show, 'CTRL+s');
      expect(saved.keepVisible, isTrue);
      expect(saved.background, isFalse);
      expect(saved.clipboard, isFalse);
      expect(saved.shortcut(DesktopShortcutAction.pause), isEmpty);
      expect(saved.shortcut(DesktopShortcutAction.discard), isEmpty);
      expect(saved.pillPosition, DesktopPillPosition.bottomCenter);
      await repository.save(
        saved
            .withShortcut(DesktopShortcutAction.pause, 'CTRL+p')
            .withShortcut(DesktopShortcutAction.discard, 'CTRL+SHIFT+x')
            .copyWith(pillPosition: DesktopPillPosition.topRight),
      );
      final restored = await repository.load();
      expect(restored.dictate, 'CTRL+d');
      expect(restored.show, 'CTRL+s');
      expect(restored.shortcut(DesktopShortcutAction.pause), 'CTRL+p');
      expect(restored.shortcut(DesktopShortcutAction.discard), 'CTRL+SHIFT+x');
      expect(restored.pillPosition, DesktopPillPosition.topRight);
    },
  );

  _shortcutCaptureTests();
  _quitTests();
}

void _shortcutCaptureTests() {
  for (final ready in [false, true]) {
    testWidgets('a bound dictation key edits a shortcut (ready=$ready)', (
      tester,
    ) async {
      final database = testDatabase();
      addTearDown(database.close);
      SharedPreferences.setMockInitialValues({
        'desktop.actions.v1': ['CTRL+d', 'CTRL+s', '0', '0', '0'],
      });
      final messenger = tester.binding.defaultBinaryMessenger;
      const channel = DesktopHost.channel;
      final capture = <Object?>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'captureShortcuts') capture.add(call.arguments);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final strings = AppStrings.of(AppLanguage.en);
      final saved = <String>[];
      await tester.pumpWidget(
        appScope(
          database: database,
          settings: AppSettings(onboarded: ready),
          child: TranscriberAppShell(
            observers: [desktopRoutes],
            home: DesktopGate(
              ready: ready,
              child: Scaffold(
                body: DesktopShortcut(
                  strings: strings,
                  title: strings.desktopPauseShortcut,
                  value: '',
                  onChanged: saved.add,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.desktopPauseShortcut));
      await tester.pumpAndSettle();
      expect(capture, [true]);
      final key = ready
          ? const MethodCall('press', 'app')
          : const MethodCall('capturedShortcut', 'press');
      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(key),
        null,
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(saved, ['CTRL+d']);
      expect(capture, [true, false]);
    });
  }
}

void _quitTests() {
  testWidgets(
    'duplicate desktop quit requests cannot discard an unconfirmed recording',
    (tester) async {
      final database = testDatabase();
      addTearDown(database.close);
      SharedPreferences.setMockInitialValues({});
      final messenger = tester.binding.defaultBinaryMessenger;
      const channel = DesktopHost.channel;
      var exits = 0;
      final drained = Completer<void>();
      var closes = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'quit') exits++;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(
        appScope(
          database: database,
          settings: const AppSettings(onboarded: true),
          child: ProviderScope(
            overrides: [
              recordingControllerProvider.overrideWith(_ActiveRecording.new),
              closeBootstrappedAppProvider.overrideWithValue(() async {
                closes++;
                await drained.future;
                await DesktopHost.quit();
              }),
            ],
            child: TranscriberAppShell(
              observers: [desktopRoutes],
              home: const DesktopGate(ready: true, child: SizedBox.shrink()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      void requestQuit() {
        final message = channel.codec.encodeMethodCall(
          const MethodCall('requestQuit'),
        );
        unawaited(messenger.handlePlatformMessage(channel.name, message, null));
      }

      await desktopRoutes.restart!();
      await tester.pumpAndSettle();
      expect(closes, 0);
      expect(exits, 0);

      requestQuit();
      requestQuit();
      await tester.pumpAndSettle();
      final strings = AppStrings.of(AppLanguage.en);
      expect(find.text(strings.desktopQuitWarning), findsOneWidget);
      expect(exits, 0);
      await tester.tap(find.text(strings.cancel));
      await tester.pumpAndSettle();
      expect(exits, 0);
      expect(closes, 0);
      expect(find.text(strings.desktopQuitWarning), findsNothing);

      requestQuit();
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, strings.desktopQuit));
      await tester.pumpAndSettle();
      requestQuit();
      await tester.pumpAndSettle();
      expect(closes, 1);
      expect(exits, 0);
      drained.complete();
      await tester.pumpAndSettle();
      expect(exits, 1);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );
}

final class _ActiveRecording extends RecordingController {
  @override
  RecordingState build() =>
      const RecordingState(active: true, path: 'take.wav');
}
