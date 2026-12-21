import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'core/l10n/device_language.dart';
import 'data/database/app_database.dart';
import 'data/models/app_settings.dart';
import 'data/repositories/settings_repository.dart';
import 'services/dictation/dictation_platform.dart';
import 'state/dictation_controller.dart';
import 'ui/keyboard/keyboard_app.dart';

/// Starts the lightweight app surface embedded in Android's input method.
Future<void> runKeyboardEntrypoint({
  bool pill = false,
  AppDatabase? database,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = database ?? AppDatabase.defaults();
  Future<void>? closing;
  Future<void> close() => closing ??= storage.close();
  const MethodChannel('transcriber/keyboard_shutdown')
      .setMethodCallHandler((call) async {
        if (call.method != 'close') throw MissingPluginException();
        await close();
      });
  final language = deviceLanguage;
  final repository = SettingsRepository(storage, defaultLanguage: language);
  var settings = AppSettings.initial(language: language);
  try {
    settings = await repository.load();
  } catch (_) {
    // Keep the input surface available if persisted settings cannot be loaded.
  }
  if (closing != null) return;
  runApp(
    KeyboardApp(
      pill: pill,
      controller: DictationController(
        settingsRepository: repository,
        pill: pill,
        platform: MethodChannelDictationPlatform(),
      ),
      storage: (load: repository.load, close: close),
      settingsPlatform: const KeyboardSettingsPlatform(),
      initialSettings: settings,
    ),
  );
}
