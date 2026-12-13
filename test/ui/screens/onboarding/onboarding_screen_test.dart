import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transcriber/core/l10n/app_strings.dart';
import 'package:transcriber/data/models/app_settings.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/data/repositories/settings_repository.dart';
import 'package:transcriber/data/repositories/update_preferences.dart';
import 'package:transcriber/services/remote/remote_api_client.dart';
import 'package:transcriber/state/providers.dart';
import 'package:transcriber/state/remote_models_provider.dart';
import 'package:transcriber/ui/screens/onboarding/onboarding_screen.dart';
import 'package:transcriber/ui/screens/share/widgets/transcriber_app_shell.dart';
import 'package:transcriber/ui/widgets/buttons.dart';

import '../../../support/app_test_fakes.dart';

void main() {
  for (final language in AppLanguage.values) {
    testWidgets('reads the ${language.code} policy before connecting', (
      tester,
    ) async {
      final database = testDatabase();
      addTearDown(database.close);
      final repository = SettingsRepository(database);
      final settings = AppSettings(
        appearance: AppearanceSettings(language: language),
      );
      final strings = AppStrings.of(language);
      final file = strings.isDe ? 'privacy-policy.md' : 'privacy-policy-en.md';
      await _openSetup(tester, repository, settings);
      final policy = find.text(strings.privacyPolicy);
      await tester.ensureVisible(policy);
      await tester.tap(policy);
      await tester.pump();
      final source = await tester.runAsync(
        () => rootBundle.loadString('docs/$file'),
      );
      await tester.pumpAndSettle();
      final chapter = strings.isDe ? 'KI-Anbieter' : 'AI providers';
      await tester.scrollUntilVisible(
        find.text(chapter),
        300,
        scrollable: find
            .descendant(
              of: find.byType(ListView).last,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await _tap(tester, chapter);
      await _expectPolicyContents(tester, strings, source!, chapter);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(chapter), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(strings.cloudNotice), findsOneWidget);
      expect(find.text(strings.obNext), findsNothing);
    });
  }

  testWidgets('setup stores only verified credentials and usable stages', (
    tester,
  ) async {
    final database = testDatabase();
    addTearDown(database.close);
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    final repository = SettingsRepository(database);
    const settings = AppSettings(
      appearance: AppearanceSettings(language: AppLanguage.en),
    );
    await repository.save(settings);
    await _openSetup(tester, repository, settings);
    final strings = AppStrings.of(settings.language);

    await _tap(tester, 'OpenAI');
    final field = find.byType(TextField);
    expect(tester.widget<TextField>(field).obscureText, isTrue);
    await tester.enterText(field, 'rejected');
    await _tap(tester, strings.connect);
    expect(await repository.apiKey(RemoteProviderId.openai), isNull);
    expect(find.text(strings.obNext), findsNothing);
    expect(find.text(strings.keyCheckFailed), findsOneWidget);

    await _tap(tester, 'DE');
    expect((await repository.load()).language, AppLanguage.de);
    expect(
      find.text(AppStrings.of(AppLanguage.de).keyCheckFailed),
      findsOneWidget,
    );
    expect(tester.widget<TextField>(field).controller!.text, 'rejected');
    expect(tester.widget<TextField>(field).obscureText, isTrue);
    await _tap(tester, 'EN');

    await tester.enterText(field, 'accepted');
    await _tap(tester, strings.connect);
    expect(field, findsNothing);
    await _tap(tester, strings.obNext);
    expect(find.text(strings.noModels), findsOneWidget);
    expect(tester.widget<PillButton>(find.byType(PillButton)).onTap, isNull);

    await _tap(tester, strings.setLlm);
    await _tap(tester, strings.obNext);
    expect((await repository.load()).onboarded, isFalse);
    await _tap(tester, strings.updateOnLaunch);
    await _tap(tester, strings.obStart);
    final saved = await repository.load();
    expect(saved.onboarded, isTrue);
    expect(saved.summarizeEnabled, isFalse);
    expect(saved.asrProvider, RemoteProviderId.openai);
    expect(await repository.apiKey(saved.asrProvider), 'accepted');
    expect(await UpdatePreferences().automatic(), isFalse);
  });
}

Future<void> _expectPolicyContents(
  WidgetTester tester,
  AppStrings strings,
  String source,
  String chapter,
) async {
  final chapterSource = source.split('## $chapter\n\n').last;
  final paragraph = chapterSource
      .split('\n')
      .firstWhere((line) => line.isNotEmpty && !line.startsWith('### '));
  expect(find.text(paragraph), findsOneWidget);
  final dictionary = strings.isDe
      ? 'Wörterbuch und Textbereinigung'
      : 'Dictionary and text cleanup';
  await tester.scrollUntilVisible(
    find.text(dictionary),
    200,
    scrollable: find.byType(Scrollable).last,
  );
  expect(find.text(dictionary), findsOneWidget);
}

Future<void> _openSetup(
  WidgetTester tester,
  SettingsRepository repository,
  AppSettings settings,
) async {
  await tester.binding.setSurfaceSize(const Size(400, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        initialSettingsProvider.overrideWithValue(settings),
        initialConnectionsProvider.overrideWithValue(const {}),
        settingsRepositoryProvider.overrideWithValue(repository),
        providerCredentialTesterProvider.overrideWithValue((_, key) async {
          if (key != 'accepted') throw StateError('Rejected by fixture');
          return null;
        }),
        remoteModelsProvider.overrideWith(
          (_, query) => query.forTranscription
              ? [RemoteModelInfo(id: settings.asrModelId(query.provider))]
              : const [],
        ),
      ],
      child: const TranscriberAppShell(home: OnboardingScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.text(label);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}
