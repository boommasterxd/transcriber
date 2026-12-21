import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/data/database/app_database.dart';
import 'package:transcriber/data/repositories/notes_repository.dart';

void main() {
  _registerLeaseUpgradeTest();
  _registerVersionTests();
  _registerTitleNormalizationTest();
  _registerFailureMigrationTests();
}

void _registerLeaseUpgradeTest() {
  test(
    'v7 recovery candidates survive the lease upgrade and stale opener',
    () async {
      final database = AppDatabase(
        NativeDatabase.memory(
          setup: (db) {
            db.execute(
              'CREATE TABLE pending_audio_deletions (path TEXT NOT NULL PRIMARY KEY)',
            );
            db.execute(
              "INSERT INTO pending_audio_deletions VALUES ('/fixture/old.wav')",
            );
            db.execute(
              'CREATE TABLE notes (id TEXT PRIMARY KEY, created_at INTEGER, '
              'title TEXT, title_search TEXT)',
            );
            db.execute('CREATE TABLE app_settings (id INTEGER PRIMARY KEY)');
            db.execute('PRAGMA user_version = 7');
          },
        ),
      );
      addTearDown(database.close);
      final repository = NotesRepository(database);
      expect(await repository.pendingAudioDeletionPaths(), [
        '/fixture/old.wav',
      ]);
      await database.migration.onUpgrade(database.createMigrator(), 7, 12);
      expect(await repository.pendingAudioDeletionPaths(), [
        '/fixture/old.wav',
      ]);
    },
  );
}

void _registerVersionTests() {
  test('a newer schema is rejected without changing its version', () async {
    final root = await Directory.systemTemp.createTemp('future-schema-');
    final file = File('${root.path}/notes.db');
    addTearDown(() => root.delete(recursive: true));
    final newer = AppDatabase(
      NativeDatabase(
        file,
        setup: (db) {
          db.execute('PRAGMA user_version = 99');
        },
      ),
    );
    await expectLater(newer.customSelect('SELECT 1').get(), throwsStateError);
    await newer.close();
    int? actual;
    final reopened = AppDatabase(
      NativeDatabase(
        file,
        setup: (db) {
          actual = db.select('PRAGMA user_version').single.values.first as int;
        },
      ),
    );
    addTearDown(reopened.close);
    await expectLater(
      reopened.customSelect('SELECT 1').get(),
      throwsStateError,
    );
    expect(actual, 99);
  });

  test(
    'v1 to v12 preserves note content and leaves title provenance unknown',
    () async {
      final database = AppDatabase(
        NativeDatabase.memory(
          setup: (database) => _seedV1Schema(database.execute),
        ),
      );
      addTearDown(database.close);

      final segments = await database
          .customSelect(
            'SELECT note_id, position, text FROM transcript_segments '
            'ORDER BY position',
          )
          .get();
      final note = await database
          .customSelect('SELECT id, title, title_is_ai_generated FROM notes')
          .getSingle();
      final columns = await database
          .customSelect('PRAGMA table_info(transcript_segments)')
          .get();

      expect(database.schemaVersion, 12);
      final match = await NotesRepository(database)
          .loadHistoryPage(query: 'es');
      expect(match.entries.single.id, 'note-1');
      expect(note.read<String>('id'), 'note-1');
      expect(note.read<String>('title'), 'Preserved note');
      expect(note.readNullable<bool>('title_is_ai_generated'), isNull);
      expect(
        segments.map(
          (row) => (
            row.read<String>('note_id'),
            row.read<int>('position'),
            row.read<String>('text'),
          ),
        ),
        [('note-1', 0, 'First segment'), ('note-1', 1, 'Second segment')],
      );
      expect(columns.map((row) => row.read<String>('name')), [
        'note_id',
        'position',
        'text',
      ]);
      expect(
        (await database.customSelect('PRAGMA foreign_keys').getSingle())
            .read<int>('foreign_keys'),
        1,
      );
      expect(
        await database.customSelect('PRAGMA foreign_key_check').get(),
        isEmpty,
      );
      await expectLater(
        database.customStatement(
          "INSERT INTO transcript_segments VALUES ('missing', 0, 'Orphan')",
        ),
        throwsA(isA<SqliteException>()),
      );
    },
  );
}

void _registerTitleNormalizationTest() {
  test('v9 repairs title search without changing displayed titles', () async {
    final root = await Directory.systemTemp.createTemp('title-normalization-');
    addTearDown(() => root.delete(recursive: true));
    final file = File('${root.path}/notes.db');
    final before = AppDatabase(NativeDatabase(file));
    try {
      await before.customSelect('SELECT 1').get();
      await before.customStatement(
        'INSERT INTO notes (id, title, title_search, speaker, source, '
        'duration_sec, created_at, asr_is_local, summary_is_local, asr_name, '
        'asr_sub, llm_name, llm_sub, gist, audio_ownership) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [
          'note',
          'Alpha\u0000Zx',
          'alpha\u0000zx',
          '',
          'file',
          0,
          0,
          0,
          0,
          '',
          '',
          '',
          '',
          '',
          'external',
        ],
      );
      await before.customStatement('PRAGMA user_version = 9');
    } finally {
      await before.close();
    }

    final reopened = AppDatabase(NativeDatabase(file));
    addTearDown(reopened.close);
    final repository = NotesRepository(reopened);
    for (final query in ['z', 'zx', 'a\u0000zx']) {
      final page = await repository.loadHistoryPage(query: query);
      expect(page.entries.single.title, 'Alpha\u0000Zx');
    }
  });
}

void _registerFailureMigrationTests() {
  _registerBackfillRollbackTest();
  _registerPartialMigrationTests();
}

void _registerBackfillRollbackTest() {
  test('failed title backfill rolls back and a later open can migrate', () async {
    final directory = await Directory.systemTemp.createTemp(
      'transcriber-migration-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/notes.sqlite');
    final failed = AppDatabase(
      NativeDatabase(
        file,
        setup: (sqlite) {
          _seedV2Schema(sqlite.execute);
          sqlite.execute(
            'CREATE TRIGGER fail_title_backfill BEFORE UPDATE OF title_search '
            "ON notes BEGIN SELECT RAISE(ABORT, 'synthetic backfill failure'); END",
          );
        },
      ),
    );
    await expectLater(
      failed.customSelect('SELECT id FROM notes').get(),
      throwsA(
        isA<SqliteException>().having(
          (error) => error.message,
          'message',
          contains('synthetic backfill failure'),
        ),
      ),
    );
    await failed.close();

    var inspectedRollback = false;
    final restarted = AppDatabase(
      NativeDatabase(
        file,
        setup: (sqlite) {
          expect(sqlite.userVersion, 2);
          final columns = sqlite.select('PRAGMA table_info(notes)');
          expect(
            columns.map((row) => row['name']),
            isNot(contains('title_search')),
          );
          expect(
            columns.map((row) => row['name']),
            isNot(contains('summary_error')),
          );
          expect(
            sqlite.select(
              "SELECT name FROM sqlite_master WHERE name = 'notes_history_order'",
            ),
            isEmpty,
          );
          sqlite.execute('DROP TRIGGER fail_title_backfill');
          inspectedRollback = true;
        },
      ),
    );
    addTearDown(restarted.close);
    final note = await NotesRepository(restarted).findById('note-1');
    expect(inspectedRollback, isTrue);
    expect(note?.title, 'Preserved note');
    expect(note?.points, ['Original point']);
    expect(note?.todos.single.text, 'Original todo');
    expect(note?.fullTranscriptText, 'Original transcript');
    expect(restarted.schemaVersion, 12);
    expect(
      (await restarted.customSelect('PRAGMA foreign_keys').getSingle())
          .read<int>('foreign_keys'),
      1,
    );
    expect(
      (await restarted.customSelect('PRAGMA user_version').getSingle())
          .read<int>('user_version'),
      12,
    );
  });
}

void _registerPartialMigrationTests() {
  test('partially applied old v4 upgrade is repaired on restart', () async {
    final database = AppDatabase(
      NativeDatabase.memory(
        setup: (sqlite) {
          _seedV2Schema(sqlite.execute);
          sqlite.execute('ALTER TABLE notes ADD COLUMN summary_error TEXT');
          sqlite.execute(
            "ALTER TABLE notes ADD COLUMN title_search TEXT NOT NULL DEFAULT ''",
          );
          sqlite.execute("UPDATE notes SET title_search = 'incomplete'");
          sqlite.execute(
            'CREATE INDEX notes_history_order ON notes (created_at DESC, id DESC)',
          );
          sqlite.execute('PRAGMA user_version = 3');
        },
      ),
    );
    addTearDown(database.close);

    final note = await NotesRepository(database)
        .loadHistoryPage(query: 'preserved');
    expect(note.entries.single.id, 'note-1');
    expect(database.schemaVersion, 12);
    expect(
      await database
          .customSelect('SELECT path FROM pending_audio_deletions')
          .get(),
      isEmpty,
    );
  });
}

void _seedV2Schema(void Function(String) execute) {
  execute(
    'CREATE TABLE app_settings ('
    'id INTEGER NOT NULL PRIMARY KEY, theme_mode TEXT NOT NULL, '
    'accent TEXT NOT NULL, language TEXT NOT NULL, '
    'transcription_language TEXT NOT NULL, asr_provider TEXT NOT NULL, '
    'summary_provider TEXT NOT NULL, asr_model TEXT NOT NULL, '
    'summary_model TEXT NOT NULL, auto_delete_audio INTEGER NOT NULL, '
    'summarize_enabled INTEGER NOT NULL, onboarded INTEGER NOT NULL)',
  );
  execute(
    'CREATE TABLE migration_state ('
    'key TEXT NOT NULL PRIMARY KEY, completed_at INTEGER NOT NULL)',
  );
  execute(
    'CREATE TABLE notes ('
    'id TEXT NOT NULL PRIMARY KEY, title TEXT NOT NULL, '
    'speaker TEXT NOT NULL, source TEXT NOT NULL, '
    'duration_sec INTEGER NOT NULL, created_at INTEGER NOT NULL, '
    'asr_is_local INTEGER NOT NULL, summary_is_local INTEGER NOT NULL, '
    'asr_name TEXT NOT NULL, asr_sub TEXT NOT NULL, '
    'llm_name TEXT NOT NULL, llm_sub TEXT NOT NULL, gist TEXT NOT NULL, '
    'audio_path TEXT, audio_ownership TEXT NOT NULL)',
  );
  for (final table in ['note_points', 'note_todos', 'transcript_segments']) {
    final todoColumn = table == 'note_todos' ? ', done INTEGER NOT NULL' : '';
    execute(
      'CREATE TABLE $table ('
      'note_id TEXT NOT NULL REFERENCES notes(id) ON DELETE CASCADE, '
      'position INTEGER NOT NULL, text TEXT NOT NULL$todoColumn, '
      'PRIMARY KEY (note_id, position))',
    );
  }
  execute(
    "INSERT INTO notes VALUES ('note-1', 'Preserved note', 'Speaker', "
    "'recording', 42, 1735689600000, 0, 0, 'ASR', 'Cloud', 'LLM', "
    "'Cloud', 'Original summary', '/external/recording.m4a', 'external')",
  );
  execute("INSERT INTO note_points VALUES ('note-1', 0, 'Original point')");
  execute("INSERT INTO note_todos VALUES ('note-1', 0, 'Original todo', 1)");
  execute(
    "INSERT INTO transcript_segments VALUES ('note-1', 0, 'Original transcript')",
  );
  execute('PRAGMA user_version = 2');
}

void _seedV1Schema(void Function(String) execute) {
  _seedV2Schema(execute);
  execute('DROP TABLE transcript_segments');
  execute(
    'CREATE TABLE transcript_segments ('
    'note_id TEXT NOT NULL REFERENCES notes(id) ON DELETE CASCADE, '
    'position INTEGER NOT NULL, '
    'time TEXT NOT NULL, '
    'text TEXT NOT NULL, '
    'PRIMARY KEY (note_id, position)'
    ')',
  );
  execute(
    "INSERT INTO transcript_segments (note_id, position, time, text) VALUES "
    "('note-1', 0, '00:00', 'First segment'), "
    "('note-1', 1, '00:05', 'Second segment')",
  );
  execute('PRAGMA user_version = 1');
  execute('PRAGMA foreign_keys = ON');
}
