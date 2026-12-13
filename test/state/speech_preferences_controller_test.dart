import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/data/models/app_settings.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/data/models/speech_preferences.dart';
import 'package:transcriber/data/repositories/settings_repository.dart';
import 'package:transcriber/state/providers.dart';
import 'package:transcriber/state/speech_preferences_controller.dart';

import 'state_test_fakes.dart';

void main() {
  test(
    'persists 200 unique spellings and rejects invalid imports atomically',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final db = createTestDatabase();
      addTearDown(db.close);
      final repo = SettingsRepository(db);
      final scope = ProviderContainer(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(repo),
          initialSettingsProvider.overrideWithValue(AppSettings.initial()),
        ],
      );
      addTearDown(scope.dispose);
      await scope.read(speechPreferencesProvider.future);
      final writer = scope.read(speechPreferencesProvider.notifier);
      final batch = List.generate(199, (index) => 'Name $index');
      expect(await writer.changeWord(next: 'Good\n<invalid>'), isFalse);
      expect(await writer.changeWord(next: batch.join('\r\n')), isTrue);
      expect(await writer.changeWord(next: 'Lübeck\nlübeck\nName 1'), isTrue);
      expect(await writer.changeWord(next: 'Overflow'), isFalse);
      expect(
        await writer.changeWord(previous: 'Lübeck', next: 'Name 1'),
        isFalse,
      );
      final saved = await SettingsRepository(db).speechPreferences();
      expect(saved.words, ['Lübeck', ...batch]);
      expect(
        await writer.changeWord(previous: 'Lübeck', next: 'Schleswig'),
        isTrue,
      );
      expect((await repo.speechPreferences()).words.first, 'Schleswig');
    },
  );

  test('an explicit editor is independent of the transcription provider', () {
    final selection = const SpeechPreferences().copyWith(
      dictation: CleanupMode.advanced,
      editor: (provider: RemoteProviderId.openai, modelId: 'gpt-4.1-nano'),
    );
    final stored = SpeechPreferences.decode(selection.encode());
    final openAi = stored.forProvider(RemoteProviderId.openai);
    expect(openAi.recordings, CleanupMode.off);
    expect(openAi.editor?.modelId, 'gpt-4.1-nano');
    expect(
      openAi.forProvider(RemoteProviderId.openai).dictation,
      CleanupMode.advanced,
    );
    expect(
      stored.forProvider(RemoteProviderId.google).dictation,
      CleanupMode.advanced,
    );
  });

  test('legacy approvals remain restricted to their original provider', () {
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
  });
}
