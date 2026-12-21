import 'package:drift/drift.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../database/app_database.dart';
import '../models/app_accent.dart';
import '../models/app_language.dart';
import '../models/app_settings.dart';
import '../models/remote_provider.dart';
import '../models/speech_preferences.dart';
import '../models/transcription_language.dart';
import 'dictation_cache.dart';

/// Persists non-secret settings in Drift and provider keys in secure storage.
class SettingsRepository {
  SettingsRepository(
    this._database, {
    FlutterSecureStorage? secureStorage,
    this._defaultLanguage = AppLanguage.en,
  }) : _secure = secureStorage ?? const FlutterSecureStorage();

  final AppDatabase _database;
  final AppLanguage _defaultLanguage;
  final FlutterSecureStorage _secure;
  late final dictationCache = DictationCache(_secure);

  static const _speechKey = 'speech_preferences_v1';

  Future<void> saveSpeechPreferences(SpeechPreferences value) =>
      _secure.write(key: _speechKey, value: value.encode());

  Future<SpeechPreferences> speechPreferences() => _speech(setup: false);

  Future<SpeechPreferences> setupSpeechPreferences() => _speech(setup: true);

  Future<SpeechPreferences> _speech({required bool setup}) async {
    final raw = await _secure.read(key: _speechKey);
    if (setup && raw == null) return SpeechPreferences.fresh;
    try {
      return SpeechPreferences.decode(raw);
    } on FormatException {
      return const SpeechPreferences();
    }
  }

  static const _settingsId = 1;
  static String _apiKeyKey(RemoteProviderId provider) =>
      'api_key_${provider.id}';

  static Iterable<String> get storageKeys sync* {
    yield _speechKey;
    for (final provider in RemoteProviderId.values) {
      yield _apiKeyKey(provider);
      yield DictationCache.storageKey(provider);
    }
  }

  Future<AppSettings> load() async {
    final row = await (_database.select(
      _database.appSettingsTable,
    )..where((table) => table.id.equals(_settingsId))).getSingleOrNull();
    return row == null
        ? AppSettings.initial(language: _defaultLanguage)
        : _fromRow(row);
  }

  Future<void> save(AppSettings settings) => _database
      .into(_database.appSettingsTable)
      .insert(_toCompanion(settings), mode: InsertMode.insertOrReplace);

  Stream<Set<TableUpdate>> get updates => _database.tableUpdates(
    TableUpdateQuery.onTable(_database.appSettingsTable),
  );

  /// Applies a user's change to the current row instead of an engine's seed.
  /// Drift opens the native SQLite transaction with BEGIN IMMEDIATE.
  Future<AppSettings> update(AppSettings Function(AppSettings) change) =>
      _database.transaction(() async {
        final next = _toCompanion(change(await load()));
        final table = _database.into(_database.appSettingsTable);
        final row = await table.insertReturning(
          next,
          onConflict: DoUpdate((_) => next),
        );
        return _fromRow(row);
      });

  Future<String?> apiKey(RemoteProviderId provider) {
    _ensureSupported(provider);
    return _secure.read(key: _apiKeyKey(provider));
  }

  Future<void> setApiKey(RemoteProviderId provider, String key) {
    _ensureSupported(provider);
    return dictationCache.rotate(
      provider,
      () => _secure.write(key: _apiKeyKey(provider), value: key),
      unchanged: () async => await apiKey(provider) == key,
    );
  }

  Future<void> deleteApiKey(RemoteProviderId provider) {
    _ensureSupported(provider);
    return dictationCache.rotate(
      provider,
      () => _secure.delete(key: _apiKeyKey(provider)),
    );
  }

  Future<Map<RemoteProviderId, bool>> connectedProviders() async {
    final entries = await Future.wait(
      RemoteProviderId.values.map((provider) async {
        final key = await apiKey(provider);
        return MapEntry(provider, key != null && key.isNotEmpty);
      }),
    );
    return Map.fromEntries(entries);
  }

  RemoteProviderId _other(RemoteProviderId provider) => switch (provider) {
    RemoteProviderId.openai => RemoteProviderId.google,
    RemoteProviderId.google => RemoteProviderId.openai,
  };

  AppSettings _fromRow(AppSettingsTableData row) {
    final asrProvider = RemoteProviderId.fromId(row.asrProvider);
    final summaryProvider = RemoteProviderId.fromId(row.summaryProvider);
    return AppSettings(
      appearance: AppearanceSettings(
        themeMode: _themeMode(row.themeMode),
        accent: AppAccent.fromId(row.accent),
        language: AppLanguage.fromCode(
          row.language,
          fallback: _defaultLanguage,
        ),
      ),
      transcription: TranscriptionSettings(
        language: TranscriptionLanguage.fromCode(row.transcriptionLanguage),
        provider: asrProvider,
        models: {
          asrProvider: row.asrModel,
          _other(asrProvider): ?row.otherAsrModel,
        },
      ),
      summary: SummarySettings(
        provider: summaryProvider,
        models: {
          summaryProvider: row.summaryModel,
          _other(summaryProvider): ?row.otherSummaryModel,
        },
        enabled: row.summarizeEnabled,
      ),
      autoDeleteAudio: row.autoDeleteAudio,
      onboarded: row.onboarded,
    );
  }

  AppSettingsTableCompanion _toCompanion(AppSettings settings) =>
      AppSettingsTableCompanion.insert(
        id: const Value(_settingsId),
        themeMode: settings.themeMode.name,
        accent: settings.accent.id,
        language: settings.language.code,
        transcriptionLanguage: settings.transcriptionLanguage.code,
        asrProvider: settings.asrProvider.id,
        summaryProvider: settings.summaryProvider.id,
        asrModel: settings.asrModelId(settings.asrProvider),
        summaryModel: settings.summaryModelId(settings.summaryProvider),
        otherAsrModel: Value(
          settings.asrModelByProvider[_other(settings.asrProvider)],
        ),
        otherSummaryModel: Value(
          settings.chatModelByProvider[_other(settings.summaryProvider)],
        ),
        autoDeleteAudio: settings.autoDeleteAudio,
        summarizeEnabled: settings.summarizeEnabled,
        onboarded: settings.onboarded,
      );

  void _ensureSupported(RemoteProviderId provider) {
    if (!RemoteProviderId.values.contains(provider)) {
      throw ArgumentError.value(provider, 'provider', 'Unsupported provider');
    }
  }

  AppThemeMode _themeMode(String value) => AppThemeMode.values.firstWhere(
    (mode) => mode.name == value,
    orElse: () => AppThemeMode.system,
  );
}
