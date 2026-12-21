import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transcriber/core/l10n/app_strings.dart';
import 'package:transcriber/data/models/app_settings.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/data/models/speech_preferences.dart';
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
      await _expectPolicyContents(tester, strings, source!);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(strings.cloudNotice), findsOneWidget);
      expect(find.text(strings.obNext), findsNothing);
    });
  }

  _credentialTests();
}

class _LockedSettings extends SettingsRepository {
  _LockedSettings(super.database);

  bool locked = true;

  @override
  Future<void> setApiKey(RemoteProviderId provider, String key) async {
    if (locked) throw PlatformException(code: 'Libsecret error');
    await super.setApiKey(provider, key);
  }
}

void _credentialTests() {
  testWidgets('setup stores only verified credentials and usable stages', (
    tester,
  ) async {
    final database = testDatabase();
    addTearDown(database.close);
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    final requests = _trackKeyboardRequests(tester);
    final repository = _LockedSettings(database);
    const settings = AppSettings(
      appearance: AppearanceSettings(language: AppLanguage.en),
    );
    await repository.save(settings);
    await _openSetup(tester, repository, settings);
    final strings = AppStrings.of(settings.language);

    await _tap(tester, 'Google Gemini');
    final geminiNotice = find.text(strings.geminiTerms);
    expect(geminiNotice, findsNothing);
    final help = find.byTooltip(strings.keyHelp);
    await tester.ensureVisible(help);
    await tester.tap(help);
    await tester.pumpAndSettle();
    expect(geminiNotice, findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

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
    expect(find.text(strings.desktopKeyring), findsOneWidget);
    expect(find.text(strings.keyCheckFailed), findsNothing);
    expect(await repository.apiKey(RemoteProviderId.openai), isNull);
    expect(find.text(strings.obNext), findsNothing);

    repository.locked = false;
    await _tap(tester, strings.connect);
    expect(field, findsNothing);
    await _tap(tester, strings.obNext);
    expect(find.text(strings.noModels), findsOneWidget);
    expect(tester.widget<PillButton>(find.byType(PillButton)).onTap, isNull);
    await _tap(tester, strings.formatMarkdown);

    await _tap(tester, strings.setLlm);
    // The dictation preview runs continuously while its step is visible.
    final dispatcher = tester.platformDispatcher;
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    await _tap(tester, strings.obNext);
    expect(find.text(strings.setupDictation(desktop: false)), findsOneWidget);
    await _tap(tester, strings.obNext);
    expect(requests.toSet(), {'getStatus', 'checkPermissionStatus'});
    expect((await repository.load()).onboarded, isFalse);
    await _tap(tester, strings.updateOnLaunch);
    await _tap(tester, strings.obStart);
    final saved = await repository.load();
    expect(saved.onboarded, isTrue);
    expect(saved.summarizeEnabled, isFalse);
    expect(saved.asrProvider, RemoteProviderId.openai);
    final speech = await repository.speechPreferences();
    expect(speech.format, TranscriptFormat.markdown);
    expect(speech.advanced, isFalse);
    expect(
      speech.streamsRecording((
        provider: saved.asrProvider,
        modelId: saved.asrModelId(saved.asrProvider),
      )),
      isTrue,
    );
    expect(await repository.apiKey(saved.asrProvider), 'accepted');
    expect(await UpdatePreferences().automatic(), isFalse);
  });
}

Future<void> _expectPolicyContents(
  WidgetTester tester,
  AppStrings strings,
  String source,
) async {
  final providers = strings.isDe ? 'KI-Anbieter' : 'AI providers';
  final paragraph = source
      .split('## $providers\n\n')
      .last
      .split('\n')
      .firstWhere((line) => line.isNotEmpty && !line.startsWith('### '));
  final dictionary = strings.isDe
      ? 'Wörterbuch und Textbereinigung'
      : 'Dictionary and text cleanup';
  final lastHeading = source.split('\n### ').last.split('\n').first;
  for (final label in [providers, paragraph, dictionary, lastHeading]) {
    final block = find.text(label);
    await tester.ensureVisible(block);
    await tester.pumpAndSettle();
    expect(block.hitTestable(), findsOneWidget);
  }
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

List<String> _trackKeyboardRequests(WidgetTester tester) {
  final messenger = tester.binding.defaultBinaryMessenger;
  const channel = MethodChannel('app/keyboard/settings');
  const permissions = MethodChannel('flutter.baseflow.com/permissions/methods');
  final requests = <String>[];
  messenger.setMockMethodCallHandler(channel, (call) async {
    requests.add(call.method);
    return {'enabled': false, 'selected': false};
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  messenger.setMockMethodCallHandler(permissions, (call) async {
    requests.add(call.method);
    return 0;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(permissions, null));
  return requests;
}
