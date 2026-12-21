import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transcriber/core/l10n/app_strings.dart';
import 'package:transcriber/core/theme/app_theme.dart';
import 'package:transcriber/data/models/app_accent.dart';
import 'package:transcriber/services/desktop/desktop_host.dart';
import 'package:transcriber/state/settings_controller.dart';
import 'package:transcriber/ui/screens/settings/desktop_settings_screen.dart';

import '../../support/app_test_fakes.dart';

void main() {
  testWidgets(
    'system-wide field discovery requires an explicit, single activation',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(1000, 1300));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final strings = AppStrings.of(AppLanguage.en);
      final result = Completer<bool>();
      var requests = 0;
      final messenger = tester.binding.defaultBinaryMessenger;
      const channel = DesktopHost.channel;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'pasteAccess') return null;
        if (call.method == 'autostart') return 'off';
        if (call.method == 'fieldDiscoveryHelp') {
          return result.isCompleted ? 'gnomeEnabled' : 'gnome';
        }
        if (call.method != 'enableFieldDiscovery') fail(call.method);
        requests++;
        return result.future;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(_app(onboarding: true));
      await tester.pumpAndSettle();

      Future<void> tap(String label) async {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await tap(strings.gnomeFieldSetup);
      expect(find.text(strings.gnomeFieldPermission), findsOneWidget);
      await tap(strings.cancel);
      expect(requests, 0);

      await tester.pumpWidget(_app(onboarding: false));
      await tester.pumpAndSettle();
      await tap(strings.desktopFieldGuide);
      await tap(strings.linuxFieldTerminal);
      await tap(strings.dismiss);
      await tap(strings.gnomeFieldSetup);
      expect(requests, 0);

      final action = tester.getCenter(find.text(strings.gnomeEnableFields));
      await tester.tapAt(action);
      await tester.pump();
      await tester.tapAt(action);
      await tester.pump();
      expect(requests, 1);
      expect(find.text(strings.gnomeFieldsEnabled), findsNothing);
      result.complete(true);
      await tester.pumpAndSettle();
      expect(find.text(strings.gnomeFieldsEnabled), findsOneWidget);
      expect(find.text(strings.gnomeEnableFields), findsNothing);
      await tap(strings.dismiss);
      expect(find.text(strings.gnomeFieldsEnabled), findsOneWidget);
      expect(find.text(strings.gnomeFieldSetup), findsNothing);
      expect(requests, 1);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );
}

Widget _app({required bool onboarding}) => ProviderScope(
  overrides: [
    settingsControllerProvider.overrideWith(TestSettingsController.new),
  ],
  child: MaterialApp(
    theme: AppTheme.build(Brightness.light, AppAccent.blue),
    home: Scaffold(
      body: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: SingleChildScrollView(
          child: DesktopSetupSection(onboarding: onboarding),
        ),
      ),
    ),
  ),
);
