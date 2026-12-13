import 'dart:io';

import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:transcriber/data/database/app_database.dart';
import 'package:transcriber/data/models/app_settings.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/data/models/transcript_note.dart';
import 'package:transcriber/services/storage/audio_cache_manager.dart';
import 'package:transcriber/services/storage/storage_paths.dart';
import 'package:transcriber/state/connections_controller.dart';
import 'package:transcriber/state/notes_controller.dart';
import 'package:transcriber/state/providers.dart';
import 'package:transcriber/state/settings_controller.dart';

final class TestSettingsController extends SettingsController {
  TestSettingsController([AppSettings? initial])
    : _initial = initial ?? AppSettings.initial();

  final AppSettings _initial;

  @override
  AppSettings build() => _initial;

  @override
  Future<AppSettings> readCurrent() async => state;
}

final class TestConnectionsController extends ConnectionsController {
  TestConnectionsController([Map<RemoteProviderId, bool>? initial])
    : _initial = initial ?? const {};

  final Map<RemoteProviderId, bool> _initial;

  @override
  Map<RemoteProviderId, bool> build() => Map.of(_initial);
}

final class TestNotesController extends NotesController {
  @override
  List<TranscriptNote> build() => const [];
}

AppDatabase testDatabase() => AppDatabase(NativeDatabase.memory());

Widget appScope({
  required AppDatabase database,
  required AppSettings settings,
  AudioCacheManager? cacheManager,
  required Widget child,
}) => ProviderScope(
  overrides: [
    databaseProvider.overrideWithValue(database),
    initialSettingsProvider.overrideWithValue(settings),
    initialConnectionsProvider.overrideWithValue(const {}),
    initialNotesProvider.overrideWithValue(const []),
    audioCacheManagerProvider.overrideWithValue(
      cacheManager ?? testAudioCacheManager(),
    ),
    settingsControllerProvider.overrideWith(
      () => TestSettingsController(settings),
    ),
    connectionsControllerProvider.overrideWith(TestConnectionsController.new),
    notesControllerProvider.overrideWith(TestNotesController.new),
  ],
  child: child,
);

AudioCacheManager testAudioCacheManager() {
  final root = Directory.systemTemp.createTempSync('transcriber_app_test_');
  addTearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });
  return AudioCacheManager(
    paths: Future.value(
      StoragePaths(
        supportRoot: Directory('${root.path}/support'),
        cacheRoot: Directory('${root.path}/cache'),
      ),
    ),
  );
}
