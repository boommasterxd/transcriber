import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transcriber/core/l10n/app_strings.dart';
import 'package:transcriber/data/models/app_settings.dart';
import 'package:transcriber/services/desktop/desktop_host.dart';
import 'package:transcriber/state/app_shutdown.dart';
import 'package:transcriber/state/recording_controller.dart';
import 'package:transcriber/ui/desktop/desktop_gate.dart';
import 'package:transcriber/ui/desktop/desktop_routes.dart';
import 'package:transcriber/ui/screens/share/widgets/transcriber_app_shell.dart';

import '../../support/app_test_fakes.dart';

void main() {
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
