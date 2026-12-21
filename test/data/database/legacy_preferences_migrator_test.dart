import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor;
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transcriber/data/database/app_database.dart';
import 'package:transcriber/data/database/legacy_preferences_migrator.dart';
import 'package:transcriber/data/models/app_language.dart';
import 'package:transcriber/data/models/app_settings.dart';
import 'package:transcriber/data/models/transcript_note.dart';
import 'package:transcriber/data/repositories/notes_repository.dart';
import 'package:transcriber/data/repositories/settings_repository.dart';

void main() {
  group('preference import', _inMemoryTests);
  _registerResumeTest();
}

void _inMemoryTests() {
  late _MigrationContext context;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    context = _MigrationContext(
      database: AppDatabase(NativeDatabase.memory()),
      preferences: await SharedPreferences.getInstance(),
      secureStorage: const FlutterSecureStorage(),
    );
  });

  tearDown(() => context.database.close());
  _registerMigrationTests(() => context);
}

class _MigrationContext {
  const _MigrationContext({
    required this.database,
    required this.preferences,
    required this.secureStorage,
  });

  final AppDatabase database;
  final SharedPreferences preferences;
  final FlutterSecureStorage secureStorage;

  LegacyPreferencesMigrator migrator({
    SharedPreferences? preferences,
    FlutterSecureStorage? secureStorage,
  }) => LegacyPreferencesMigrator(
    database: database,
    preferences: preferences ?? this.preferences,
    secureStorage: secureStorage ?? this.secureStorage,
  );
}

void _registerMigrationTests(_MigrationContext Function() contextFactory) {
  test('note identities survive batch boundaries and escaped JSON', () async {
    final context = contextFactory();
    final rows = List.generate(65, (i) => _note('id-$i,"]\\').toJson());
    await context.preferences.setString(
      'notes',
      jsonEncode([...rows, rows.first]),
    );
    await context.migrator().migrate();
    expect(await NotesRepository(context.database).load(), hasLength(65));
    expect(await _recoveredNotes(context), [rows.first]);
  });

  test('a malformed last record never commits earlier batches', () async {
    final context = contextFactory();
    final rows = List.generate(40, (i) => jsonEncode(_note('id-$i').toJson()));
    final raw = '[${rows.join(',')},]';
    await context.preferences.setString('notes', raw);
    await context.migrator().migrate();
    expect(context.preferences.getString('notes'), raw);
    expect(await NotesRepository(context.database).load(), isEmpty);
  });

  test(
    'delayed import preserves current settings and complete note families',
    () async {
      final context = contextFactory();
      final db = context.database;
      final repo = NotesRepository(db);
      final settings = SettingsRepository(db);
      await settings.save(AppSettings.initial(language: AppLanguage.en));
      await repo.saveAll([_note('current'), _note('collision')]);
      await _seedLegacyStorage(context, _note('old'));
      final collision = _note('collision').toJson()
        ..['title'] = 'Old title'
        ..['points'] = ['Old', 'Additional point'];
      await context.preferences.setString(
        'notes',
        jsonEncode([collision, _note('old').toJson()]),
      );
      await _migrate(context);
      expect((await settings.load()).language, AppLanguage.en);
      expect(
        (await repo.load()).map((n) => n.id),
        unorderedEquals(['current', 'collision', 'old']),
      );
      final current = await repo.findById('collision');
      expect(current?.title, 'Legacy title');
      expect(current?.points, ['Legacy point']);
      expect((await repo.findById('old'))?.points, ['Legacy point']);
      expect(await _recoveredNotes(context), collision);
    },
  );

  _registerPartialMigrationTest(contextFactory);
  _registerFailedMigrationTest(contextFactory);
  _registerConcurrentMigrationTest(contextFactory);
}

void _registerPartialMigrationTest(
  _MigrationContext Function() contextFactory,
) {
  test(
    'partitions mixed notes through interrupted recovery writes and removal',
    () async {
      final context = contextFactory();
      final note = _note('valid');
      final invalid = {'id': 'invalid'};
      final duplicate = note.toJson();
      final raw = jsonEncode([note.toJson(), invalid, duplicate, invalid]);
      await context.preferences.setString('notes', raw);
      final preferences = _ReadTrackingPreferences(context.preferences);
      final migrator = context.migrator(preferences: preferences);
      final previous = {'id': 'previously rejected'};
      await context.preferences.setString(
        LegacyPreferencesMigrator.rejectedNotesRecoveryKey,
        jsonEncode([previous]),
      );
      final db = context.database;
      await db.customStatement('''
        CREATE TRIGGER reject_backup BEFORE INSERT ON note_import_recovery
        BEGIN SELECT RAISE(ABORT, 'backup unavailable'); END
      ''');
      await expectLater(migrator.migrate(), throwsA(isA<Exception>()));
      expect(context.preferences.getString('notes'), raw);
      expect(await _recoveredNotes(context), isNull);
      expect(await NotesRepository(db).load(), isEmpty);
      await db.customStatement('DROP TRIGGER reject_backup');
      preferences.removeOverride = (_) async => false;
      await migrator.migrate();
      expect((await NotesRepository(db).load()).single.id, note.id);
      expect(context.preferences.getString('notes'), raw);
      final expectedRecovery = [previous, invalid, duplicate];
      expect(await _recoveredNotes(context), expectedRecovery);
      await NotesRepository(db).remove(note.id);
      preferences.reads.clear();
      await context.preferences.clear();
      preferences.removeOverride = null;

      await migrator.migrate();
      expect(preferences.reads, isEmpty);
      expect(context.preferences.containsKey('notes'), isFalse);
      expect(await _recoveredNotes(context), expectedRecovery);
      expect(
        await context.database.select(context.database.notesTable).get(),
        isEmpty,
      );
    },
  );
}

Future<Object?> _recoveredNotes(_MigrationContext context) async {
  final row = await context.database
      .customSelect('SELECT payload FROM note_import_recovery')
      .getSingleOrNull();
  return row == null ? null : jsonDecode(row.read<String>('payload'));
}

void _registerFailedMigrationTest(_MigrationContext Function() contextFactory) {
  test(
    'rolls back failed imports and retries before cleaning legacy data',
    () async {
      final context = contextFactory();
      final note = _note('retry');
      await _seedLegacyStorage(context, note);
      await context.database.customStatement('''
      CREATE TRIGGER reject_legacy_note BEFORE INSERT ON notes
      BEGIN SELECT RAISE(ABORT, 'import unavailable'); END
    ''');

      await expectLater(_migrate(context), throwsA(isA<Exception>()));
      expect(
        await context.database.select(context.database.notesTable).get(),
        isEmpty,
      );
      expect(
        await context.database.select(context.database.appSettingsTable).get(),
        isEmpty,
      );
      expect(
        await context.database
            .select(context.database.migrationStateTable)
            .get(),
        isEmpty,
      );
      expect(context.preferences.containsKey('notes'), isTrue);
      expect(context.preferences.containsKey('app_settings'), isTrue);
      expect(await context.secureStorage.read(key: 'hf_token'), 'legacy-token');

      // A retry must reuse the durable rows even after final publication fails.
      await context.database.customStatement('''
        CREATE TRIGGER forbid_replay BEFORE INSERT ON legacy_stage_notes
        BEGIN SELECT RAISE(ABORT, 'replayed completed batch'); END
      ''');
      await context.database.customStatement('DROP TRIGGER reject_legacy_note');
      await _migrate(context);
      await _expectAtomicMigration(context, note);
    },
  );
}

void _registerConcurrentMigrationTest(
  _MigrationContext Function() contextFactory,
) {
  test('concurrent preparations import the legacy snapshot once', () async {
    final context = contextFactory();
    final note = _note('concurrent');
    await context.preferences.setString('notes', jsonEncode([note.toJson()]));
    // A second replacement would attempt to delete the note already imported.
    await context.database.customStatement('''
      CREATE TRIGGER reject_legacy_replacement BEFORE DELETE ON notes
      BEGIN SELECT RAISE(ABORT, 'legacy snapshot already imported'); END
    ''');
    final first = _ReadTrackingPreferences(context.preferences);
    final second = _ReadTrackingPreferences(context.preferences);

    await Future.wait([
      context.migrator(preferences: first).migrate(),
      context.migrator(preferences: second).migrate(),
    ]);

    expect(first.reads, ['app_settings', 'notes']);
    expect(second.reads, ['app_settings', 'notes']);
    final imported = await context.database
        .select(context.database.notesTable)
        .getSingle();
    expect(imported.id, note.id);
  });
}

class _ReadTrackingPreferences implements SharedPreferences {
  _ReadTrackingPreferences(this.delegate);

  final SharedPreferences delegate;
  final reads = <String>[];
  Future<bool> Function(String key)? removeOverride;

  @override
  Future<void> reload() => delegate.reload();

  @override
  Object? get(String key) => delegate.get(key);

  @override
  String? getString(String key) {
    reads.add(key);
    return delegate.getString(key);
  }

  @override
  Future<bool> remove(String key) =>
      removeOverride?.call(key) ?? delegate.remove(key);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _seedLegacyStorage(
  _MigrationContext context,
  TranscriptNote note,
) async {
  await context.preferences.setString(
    'app_settings',
    jsonEncode(
      AppSettings.initial(language: AppLanguage.de)
          .copyWith(onboarded: true)
          .toJson()
        ..['summaryProvider'] = 'anthropic'
        ..['asrModelByProvider'] = {
          'openai': 'saved-speech',
          'google': 'current',
        }
        ..['chatModelByProvider'] = {'openai': 'saved-chat', 'anthropic': 'old'}
        ..['asrMode'] = 'local',
    ),
  );
  await context.preferences.setString('notes', jsonEncode([note.toJson()]));
  await context.secureStorage.write(key: 'hf_token', value: 'legacy-token');
  await context.secureStorage.write(
    key: 'api_key_anthropic',
    value: 'obsolete-key',
  );
}

Future<void> _migrate(_MigrationContext context) async {
  final migrator = context.migrator();
  if (await migrator.migrate()) await migrator.cleanupObsoleteCredentials();
}

Future<void> _expectAtomicMigration(
  _MigrationContext context,
  TranscriptNote note,
) async {
  final settings = await context.database
      .select(context.database.appSettingsTable)
      .get();
  final notes = await context.database
      .select(context.database.notesTable)
      .get();
  final migrationState = await context.database
      .select(context.database.migrationStateTable)
      .get();

  expect(settings.single.onboarded, isTrue);
  expect(settings.single.language, 'de');
  expect(settings.single.summaryProvider, 'google');
  final saved = await SettingsRepository(context.database).load();
  expect(
    saved.asrModelByProvider.values,
    unorderedEquals(['current', 'saved-speech']),
  );
  expect(saved.chatModelByProvider.values, contains('saved-chat'));
  expect(saved.chatModelByProvider.values, isNot(contains('old')));
  expect(notes.single.id, note.id);
  expect(context.preferences.containsKey('app_settings'), isFalse);
  expect(context.preferences.containsKey('notes'), isFalse);
  expect(await context.secureStorage.read(key: 'hf_token'), isNull);
  expect(await context.secureStorage.read(key: 'api_key_anthropic'), isNull);
  expect(
    migrationState.map((row) => row.key),
    contains(LegacyPreferencesMigrator.marker),
  );
}

TranscriptNote _note(String id) => TranscriptNote(
  metadata: NoteMetadata(
    id: id,
    title: 'Legacy title',
    speaker: 'Legacy speaker',
    source: NoteSource.file,
    durationSec: 12,
    createdAt: DateTime.utc(2025, 1, 1),
  ),
  origins: const NoteOrigins(
    asrIsLocal: true,
    summaryIsLocal: false,
    asrName: 'Whisper Base',
    asrSub: 'Local',
    llmName: 'Gemma',
    llmSub: 'Local',
  ),
  content: NoteContent(
    gist: 'Legacy gist',
    points: const ['Legacy point'],
    todos: [TodoItem(text: 'Legacy todo')],
    transcript: const [TranscriptLine(text: 'Legacy transcript')],
  ),
  audioPath: '/external/legacy.m4a',
);

final class _InterruptSecondBatch extends QueryInterceptor {
  @override
  Future<void> runCustom(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    if (statement.startsWith('UPDATE legacy_progress') && args.single == 64) {
      throw StateError('Interrupted second batch');
    }
    return executor.runCustom(statement, args);
  }
}

void _registerResumeTest() {
  test('old staged title keys are rebuilt before publishing', () async {
    final root = await Directory.systemTemp.createTemp('legacy-index-');
    addTearDown(() => root.delete(recursive: true));
    final file = File('${root.path}/notes.db');
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final rows = List.generate(65, (i) => _note('item-$i').toJson());
    const title = 'Before\u0000Zebra';
    rows.first['title'] = title;
    final raw = jsonEncode(rows);
    await prefs.setString('notes', raw);
    await _interruptImport(file, prefs, raw);
    final db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);
    await db.customStatement(
      'UPDATE legacy_progress SET source = substr(source, 5)',
    );
    await db.customStatement(
      "UPDATE legacy_stage_notes SET title_search = 'before' WHERE id = 'item-0'",
    );
    await LegacyPreferencesMigrator(database: db, preferences: prefs).migrate();
    final repository = NotesRepository(db);
    expect((await repository.findById('item-0'))?.title, title);
    for (final query in ['ze', 'zebra']) {
      final result = await repository.loadHistoryPage(query: query);
      expect(result.entries.single.id, 'item-0');
    }
  });

  test(
    'reopening resumes after the last committed batch without replay',
    () async {
      final root = await Directory.systemTemp.createTemp('legacy-resume-');
      addTearDown(() => root.delete(recursive: true));
      final file = File('${root.path}/notes.db');
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final raw = jsonEncode(
        List.generate(65, (i) => _note('item-$i').toJson()),
      );
      await prefs.setString('notes', raw);
      await _interruptImport(file, prefs, raw);
      final db = AppDatabase(NativeDatabase(file));
      addTearDown(db.close);
      await db.customStatement('''
      CREATE TRIGGER reject_replayed_rows BEFORE INSERT ON legacy_stage_notes
      WHEN EXISTS (SELECT 1 FROM legacy_stage_notes WHERE id = new.id)
      BEGIN SELECT RAISE(ABORT, 'replayed row'); END
    ''');
      final progress = await db
          .customSelect('SELECT completed FROM legacy_progress')
          .getSingle();
      expect(progress.read<int>('completed'), 32);
      await LegacyPreferencesMigrator(
        database: db,
        preferences: prefs,
      ).migrate();
      final notes = await NotesRepository(db).load();
      expect(notes.map((note) => note.id).toSet(), {
        for (var i = 0; i < 65; i++) 'item-$i',
      });
      expect(prefs.containsKey('notes'), isFalse);
      expect(
        await db
            .customSelect(
              "SELECT name FROM sqlite_master WHERE name LIKE 'legacy_%'",
            )
            .get(),
        isEmpty,
      );
    },
  );
}

Future<void> _interruptImport(
  File file,
  SharedPreferences prefs,
  String raw,
) async {
  final first = AppDatabase(
    NativeDatabase(file).interceptWith(_InterruptSecondBatch()),
  );
  try {
    await expectLater(
      LegacyPreferencesMigrator(database: first, preferences: prefs).migrate(),
      throwsStateError,
    );
    expect(await NotesRepository(first).load(), isEmpty);
    expect(prefs.getString('notes'), raw);
  } finally {
    await first.close();
  }
}
