import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transcriber/app_bootstrap.dart';
import 'package:transcriber/core/platform.dart';
import 'package:transcriber/data/database/app_database.dart';
import 'package:transcriber/data/models/app_settings.dart';
import 'package:transcriber/data/models/desktop_preferences.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/data/models/speech_preferences.dart';
import 'package:transcriber/data/repositories/desktop_preferences_repository.dart';
import 'package:transcriber/data/repositories/settings_repository.dart';
import 'package:transcriber/keyboard_entrypoint.dart';
import 'package:transcriber/main.dart' as application;
import 'package:transcriber/services/desktop/window_host.dart';
import 'package:transcriber/services/dictation/live_socket.dart';
import 'package:transcriber/services/storage/audio_cache_manager.dart';
import 'package:transcriber/share_entrypoint.dart';

import 'offline_provider_http.dart';
import 'offline_provider_socket.dart';

// Select this target only in a disposable offline OS profile or Android emulator.
Future<void> main() => _runOffline((fixture) async {
  if (isDesktop) {
    await WindowHost.readMotion();
    await DesktopPreferencesRepository().save(DesktopPreferences.fresh);
  }
  await application.bootstrapApplication(loadBootstrap: fixture.bootstrap);
});

// Each native engine resolves its entry point in this alternate root library.
@pragma('vm:entry-point')
Future<void> keyboardMain() => _runOffline((fixture) async {
  await runKeyboardEntrypoint(database: await fixture.openDatabase());
});

@pragma('vm:entry-point')
Future<void> pillMain() => _runOffline((fixture) async {
  await runKeyboardEntrypoint(
    pill: true,
    database: await fixture.openDatabase(),
  );
});

@pragma('vm:entry-point')
Future<void> shareMain() => _runOffline(
  (fixture) => runShareEntrypoint(loadBootstrap: fixture.bootstrap),
);

Future<void> _runOffline(Future<void> Function(_Fixture) launch) async {
  if (!kDebugMode) throw StateError('The offline target requires debug mode.');
  const selection = String.fromEnvironment('OFFLINE_PROVIDER');
  final provider = switch (selection) {
    'openai' => RemoteProviderId.openai,
    'gemini' => RemoteProviderId.google,
    _ => throw StateError('Set OFFLINE_PROVIDER to openai or gemini.'),
  };
  final fixture = _Fixture(provider);
  await runWithDebugLiveSocket(
    () => http.runWithClient(
      () => HttpOverrides.runZoned(
        () async {
          WidgetsFlutterBinding.ensureInitialized();
          SharedPreferences.setMockInitialValues({});
          FlutterSecureStorage.setMockInitialValues({});
          await launch(fixture);
        },
        createHttpClient: (_) =>
            throw StateError('Offline fixture blocked HTTP.'),
      ),
      () => OfflineProviderHttp(provider),
    ),
    offlineProviderSocket(provider),
  );
}

final class _Fixture {
  _Fixture(this.provider);

  final RemoteProviderId provider;

  late final _settings = AppSettings(
    onboarded: true,
    transcription: TranscriptionSettings(provider: provider),
    summary: SummarySettings(provider: provider),
  );

  Future<AppDatabase> openDatabase() async {
    final database = AppDatabase(NativeDatabase.memory());
    final repository = SettingsRepository(database);
    try {
      await repository.save(_settings);
      await repository.setApiKey(provider, offlineProviderKey);
      await repository.saveSpeechPreferences(SpeechPreferences.fresh);
      return database;
    } on Object {
      await database.close();
      rethrow;
    }
  }

  Future<AppBootstrapData> bootstrap() async => AppBootstrapData(
    database: await openDatabase(),
    settings: _settings,
    connections: {provider: true},
    notes: const [],
    cacheManager: AudioCacheManager(),
    lifecycle: (
      ownsDatabase: true,
      runMaintenance: null,
      recoverPendingAudioDeletes: false,
    ),
  );
}
