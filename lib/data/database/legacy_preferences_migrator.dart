import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_accent.dart';
import '../models/app_language.dart';
import '../models/app_settings.dart';
import '../models/remote_provider.dart';
import '../models/transcription_language.dart';
import 'legacy_import_stage.dart';
import '../repositories/settings_repository.dart';
import 'app_database.dart';
import 'legacy_notes_decoder.dart';

/// Imports the pre-Drift SharedPreferences payload exactly once.
class LegacyPreferencesMigrator {
  LegacyPreferencesMigrator({
    required this.database,
    required this.preferences,
    this.defaultLanguage = AppLanguage.en,
    FlutterSecureStorage? secureStorage,
  }) : secureStorage = secureStorage ?? const FlutterSecureStorage();

  final AppDatabase database;
  final SharedPreferences preferences;
  final AppLanguage defaultLanguage;
  final FlutterSecureStorage secureStorage;

  static const marker = 'shared_preferences_v1';
  static const rejectedNotesRecoveryKey = 'legacy_unimported_notes_v1';
  static const _cleanupClassified = '${marker}_cleanup_classified';
  static const _notesClassified = '${marker}_note_partition_classified';
  static const _recoveryClassified = '${marker}_recovery_sqlite';
  static const _credentialsCleaned = '${marker}_credentials_cleaned';
  static const _settingsKey = 'app_settings';
  static const _notesKey = 'notes';
  static const _pendingPreferenceMarkers = {
    _settingsKey: '${marker}_cleanup_settings',
    _notesKey: '${marker}_cleanup_notes',
    rejectedNotesRecoveryKey: '${marker}_cleanup_recovery',
  };
  static const obsoleteCredentialKeys = [
    'hf_token',
    'api_key_anthropic',
    'api_key_openrouter',
  ];

  /// Imports legacy data and returns whether deferred credential cleanup is due.
  Future<bool> migrate() async {
    final markers = await _prepareAndClassify();

    final removed = <String>[];
    for (final entry in _pendingPreferenceMarkers.entries) {
      if (markers.contains(entry.value) && await _removePreference(entry.key)) {
        removed.add(entry.value);
      }
    }
    if (removed.isNotEmpty) {
      await (database.delete(
        database.migrationStateTable,
      )..where((row) => row.key.isIn(removed))).go();
    }
    return !markers.contains(_credentialsCleaned);
  }

  Future<Set<String>> _prepareAndClassify() async {
    final markers = await _readMarkers();
    final checkSettings = !markers.contains(_cleanupClassified);
    final checkNotes = !markers.contains(_notesClassified);
    if (!checkSettings &&
        !checkNotes &&
        markers.contains(_recoveryClassified)) {
      return markers;
    }

    final settings = checkSettings ? _readSettings() : null;
    final notes = checkNotes
        ? await decodeLegacyNotes(
            _readRawNotes(),
            includeValues: !markers.contains(marker),
          )
        : null;
    if (notes != null && !markers.contains(marker)) {
      await LegacyImportStage(database, marker).prepare(notes);
    }
    return database.transaction(
      () => _classifyLegacyPreferences(settings, notes),
    );
  }

  Future<Set<String>> _classifyLegacyPreferences(
    _LegacyValue<AppSettings>? preparedSettings,
    LegacyNotes? preparedNotes,
  ) async {
    // A peer engine may have committed while the notes were being decoded.
    // Read the durable markers again under the same write lock as the import.
    final markers = await _readMarkers();
    final settings = markers.contains(_cleanupClassified)
        ? null
        : preparedSettings;
    final notes = markers.contains(_notesClassified) ? null : preparedNotes;
    final archive = !markers.contains(_recoveryClassified);
    if (settings == null && notes == null && !archive) return markers;

    final needsImport = !markers.contains(marker);
    var removeSettings = settings?.canRemove ?? false;
    if (needsImport) {
      final current = await database
          .select(database.appSettingsTable)
          .getSingleOrNull();
      if (current == null) {
        await SettingsRepository(database).save(settings!.value);
      } else {
        removeSettings = false;
      }
      await LegacyImportStage(database, marker).publish(notes!);
    }

    final rejected = notes?.rejected;
    final prior = archive ? preferences.get(rejectedNotesRecoveryKey) : null;
    await _archiveRecovery(prior, rejected);
    // Never rewrite the preferences file until recovery data is committed.
    final added = [
      if (needsImport) marker,
      if (settings != null) _cleanupClassified,
      if (archive) _recoveryClassified,
      if (prior != null) _pendingPreferenceMarkers[rejectedNotesRecoveryKey]!,
      if (removeSettings) _pendingPreferenceMarkers[_settingsKey]!,
      if (notes != null) _notesClassified,
      if (rejected != null) _pendingPreferenceMarkers[_notesKey]!,
    ];
    await _recordMarkers(added);
    return markers..addAll(added);
  }

  Future<void> _archiveRecovery(Object? prior, List<Object?>? rejected) async {
    if (prior is String && prior.length > 524288) {
      // Preserve large recovery payloads verbatim without parsing them.
      await _archive('previous', prior);
      prior = null;
    }
    if (prior == null && (rejected == null || rejected.isEmpty)) return;
    await _archive(
      rejectedNotesRecoveryKey,
      await mergeLegacyRecoveryRecords(prior, rejected ?? []),
    );
  }

  Future<void> _archive(String source, String payload) =>
      database.customStatement(
        'INSERT INTO note_import_recovery (source, payload) VALUES (?, ?)',
        [source, payload],
      );

  Future<Set<String>> _readMarkers() async {
    final table = database.migrationStateTable;
    final query = database.selectOnly(table)
      ..addColumns([table.key])
      ..where(
        table.key.isIn([
          marker,
          _cleanupClassified,
          _notesClassified,
          _credentialsCleaned,
          _recoveryClassified,
          ..._pendingPreferenceMarkers.values,
        ]),
      );
    return {for (final row in await query.get()) row.read(table.key)!};
  }

  Future<void> _recordMarkers(Iterable<String> keys) async {
    final completedAt = DateTime.now().millisecondsSinceEpoch;
    await database.batch((batch) {
      batch.insertAll(database.migrationStateTable, [
        for (final key in keys)
          MigrationStateTableCompanion.insert(
            key: key,
            completedAt: completedAt,
          ),
      ], mode: InsertMode.insertOrIgnore);
    });
  }

  Future<bool> _removePreference(String key) async {
    try {
      return await preferences.remove(key);
    } catch (_) {
      return false;
    }
  }

  /// Removes obsolete keys after bootstrap and retries on a later startup.
  Future<void> cleanupObsoleteCredentials() async {
    try {
      if ((await _readMarkers()).contains(_credentialsCleaned)) return;
      var allRemoved = true;
      for (final key in obsoleteCredentialKeys) {
        if (!await _removeCredential(key)) allRemoved = false;
      }
      if (allRemoved) await _recordMarkers([_credentialsCleaned]);
    } catch (_) {
      // A failed cleanup or marker write must not interrupt an active app.
    }
  }

  Future<bool> _removeCredential(String key) async {
    try {
      await secureStorage.delete(key: key);
      return true;
    } catch (_) {
      return false;
    }
  }

  _LegacyValue<AppSettings> _readSettings() {
    try {
      final raw = preferences.getString(_settingsKey);
      if (raw == null) {
        return _LegacyValue(AppSettings.initial(language: defaultLanguage));
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map) throw const FormatException('settings object');
      final json = decoded.cast<String, dynamic>();
      final asrProvider = _provider(
        json['asrProvider'],
        RemoteProviderId.google,
      );
      final summaryProvider = _provider(
        json['summaryProvider'],
        RemoteProviderId.google,
      );
      final settings = AppSettings(
        appearance: AppearanceSettings(
          themeMode: _themeMode(json),
          accent: AppAccent.fromId(json['accent'] as String?),
          language: AppLanguage.fromCode(
            json['language'] as String?,
            fallback: defaultLanguage,
          ),
        ),
        transcription: TranscriptionSettings(
          language: TranscriptionLanguage.fromCode(
            json['transcriptionLanguage'] as String?,
          ),
          provider: asrProvider,
          models: _selectedModel(json['asrModelByProvider'], asrProvider),
        ),
        summary: SummarySettings(
          provider: summaryProvider,
          models: _selectedModel(json['chatModelByProvider'], summaryProvider),
          enabled: json['summarizeEnabled'] as bool? ?? true,
        ),
        autoDeleteAudio: json['autoDeleteAudio'] as bool? ?? false,
        onboarded: json['onboarded'] as bool? ?? false,
      );
      return _LegacyValue(settings, canRemove: true);
    } catch (_) {
      return _LegacyValue(AppSettings.initial(language: defaultLanguage));
    }
  }

  String? _readRawNotes() {
    try {
      return preferences.getString(_notesKey);
    } catch (_) {
      return null;
    }
  }

  Map<RemoteProviderId, String> _selectedModel(
    Object? value,
    RemoteProviderId provider,
  ) {
    if (value is! Map) return const {};
    final model = value[provider.id];
    return model is String && model.isNotEmpty ? {provider: model} : const {};
  }

  RemoteProviderId _provider(Object? value, RemoteProviderId fallback) =>
      value == RemoteProviderId.openai.id
      ? RemoteProviderId.openai
      : value == RemoteProviderId.google.id
      ? RemoteProviderId.google
      : fallback;

  AppThemeMode _themeMode(Map<String, dynamic> json) {
    final value = json['themeMode'];
    if (value is String) {
      return AppThemeMode.values.firstWhere(
        (mode) => mode.name == value,
        orElse: () => AppThemeMode.system,
      );
    }
    return switch (json['brightness']) {
      'dark' => AppThemeMode.dark,
      'light' => AppThemeMode.light,
      _ => AppThemeMode.system,
    };
  }
}

final class _LegacyValue<T> {
  const _LegacyValue(this.value, {this.canRemove = false});

  final T value;
  final bool canRemove;
}
