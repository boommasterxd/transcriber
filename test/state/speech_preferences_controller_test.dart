import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/data/models/app_settings.dart';
import 'package:transcriber/data/models/processing_speed.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/data/models/speech_preferences.dart';
import 'package:transcriber/data/repositories/settings_repository.dart';
import 'package:transcriber/state/connections_controller.dart';
import 'package:transcriber/state/providers.dart';
import 'package:transcriber/state/speech_preferences_controller.dart';

import 'state_test_fakes.dart';

void main() {
  late SettingsRepository repo;
  late ProviderContainer scope;
  late SpeechPreferences defaults;
  late SpeechPreferencesController writer;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    final db = createTestDatabase();
    addTearDown(db.close);
    repo = SettingsRepository(db);
    scope = ProviderContainer(
      overrides: [
        settingsRepositoryProvider.overrideWithValue(repo),
        initialSettingsProvider.overrideWithValue(AppSettings.initial()),
        initialConnectionsProvider.overrideWithValue(const {
          RemoteProviderId.google: true,
          RemoteProviderId.openai: true,
        }),
      ],
    );
    addTearDown(scope.dispose);
    defaults = await scope.read(speechPreferencesProvider.future);
    writer = scope.read(speechPreferencesProvider.notifier);
  });

  test(
    'persists 200 unique spellings and rejects invalid imports atomically',
    () => _checkDictionaryEdits(repo, writer),
  );

  test(
    'AI editing offers the summary default until a model is chosen',
    () => _checkEditorDefaults(defaults),
  );

  test(
    'enables a separate cleanup model only after advanced confirmation',
    () async {
      final connections = scope.read(connectionsControllerProvider.notifier);
      const editor = (provider: RemoteProviderId.openai, modelId: 'gpt-6-luna');
      final revision = connections.catalogRevision(editor.provider);

      expect(defaults.recordings, CleanupMode.off);
      expect(defaults.dictation, CleanupMode.automatic);
      expect(await writer.setEditor(editor, revision), isFalse);
      expect(await writer.select(CleanupMode.advanced), isFalse);
      expect(
        await writer.select(
          CleanupMode.advanced,
          confirmed: defaults.selection(RemoteProviderId.google),
        ),
        isTrue,
      );
      expect(await writer.setEditor(editor, revision), isTrue);
      expect(
        await writer.setSpeed(
          RemoteStage.cleanup,
          editor,
          ProcessingSpeed.fast,
        ),
        isTrue,
      );
      final stored = await repo.speechPreferences();
      expect(stored.forProvider(RemoteProviderId.google).editor, editor);
      expect(
        stored.speeds.forModel(
          RemoteStage.cleanup,
          editor.provider,
          editor.modelId,
        ),
        ProcessingSpeed.fast,
      );
      expect(await writer.select(CleanupMode.off), isTrue);
      expect(await writer.setEditor(editor, revision), isFalse);
      expect(
        await writer.setSpeed(
          RemoteStage.cleanup,
          editor,
          ProcessingSpeed.standard,
        ),
        isFalse,
      );
    },
  );

  test(
    'legacy approvals remain restricted to their original provider',
    _checkLegacyApproval,
  );
}

void _checkEditorDefaults(SpeechPreferences defaults) {
  final settings = AppSettings.initial();
  for (final provider in RemoteProviderId.values) {
    expect(defaults.selection(provider), (
      provider: provider,
      modelId: settings.summaryModelId(provider),
    ));
  }
  const saved = (
    provider: RemoteProviderId.google,
    modelId: 'gemini-3.8-flash',
  );
  final restored = SpeechPreferences.decode(
    defaults.copyWith(editor: saved).encode(),
  );
  expect(restored.selection(RemoteProviderId.google), saved);
}

void _checkLegacyApproval() {
  final legacy = SpeechPreferences.decode(
    '{"words":[],"recordings":"advanced","recordingEditor":"gpt-5.6-luna"}',
  );
  expect(
    legacy.forProvider(RemoteProviderId.openai).recordings,
    CleanupMode.advanced,
  );
  expect(
    legacy.forProvider(RemoteProviderId.google).recordings,
    CleanupMode.off,
  );
  final dictation = SpeechPreferences.decode(
    '{"words":[],"dictation":"advanced","dictationEditor":"gemini-3.8-flash"}',
  );
  expect(
    dictation.forProvider(RemoteProviderId.google).dictation,
    CleanupMode.advanced,
  );
  expect(
    dictation.forProvider(RemoteProviderId.openai).dictation,
    CleanupMode.automatic,
  );
}

Future<void> _checkDictionaryEdits(
  SettingsRepository repo,
  SpeechPreferencesController writer,
) async {
  final batch = List.generate(199, (index) => 'Name $index');
  expect(await writer.changeWord(next: 'Good\n<invalid>'), isFalse);
  expect(await writer.changeWord(next: batch.join('\r\n')), isTrue);
  expect(await writer.changeWord(next: 'Lübeck\nlübeck\nName 1'), isTrue);
  expect(await writer.changeWord(next: 'Overflow'), isFalse);
  expect(await writer.changeWord(previous: 'Lübeck', next: 'Name 1'), isFalse);
  final saved = await repo.speechPreferences();
  expect(saved.words, ['Lübeck', ...batch]);
  expect(
    await writer.changeWord(previous: 'Lübeck', next: 'Schleswig'),
    isTrue,
  );
  expect((await repo.speechPreferences()).words.first, 'Schleswig');
}
