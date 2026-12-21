import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

import 'database_error_boundary.dart';
import 'history_search_schema.dart';
import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    AppSettingsTable,
    NotesTable,
    NotePointsTable,
    NoteTodosTable,
    TranscriptSegmentsTable,
    MigrationStateTable,
    PendingAudioDeletionsTable,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  static const sqliteBusyTimeoutMs = 2000;
  static final _desktop = Platform.isLinux || Platform.isWindows;

  AppDatabase.sanitized(DatabaseConnection connection)
    : super(connection.interceptWith(DatabaseErrorBoundary()));

  AppDatabase.defaults()
    : this.sanitized(
        driftDatabase(
          name: 'transcriber',
          native: DriftNativeOptions(
            databaseDirectory: _desktop ? getApplicationSupportDirectory : null,
            tempDirectoryPath: _desktop
                ? () async => (await getApplicationCacheDirectory()).path
                : null,
            // Desktop has one client. Let close() wait for the worker to
            // finalize its statements before Flutter shuts down the engine.
            shareAcrossIsolates: !_desktop,
            setup: (database) =>
                database.execute('PRAGMA busy_timeout = $sqliteBusyTimeoutMs'),
          ),
        ),
      );

  @override
  int get schemaVersion => 12;

  // Detect both local and external writes without opening a manual transaction
  // on the shared isolate. Retry once under Drift's lock on contention.
  Future<T> readSnapshot<T>(Future<T> Function() read) async {
    final before = await _revision();
    final result = await read();
    if (before == await _revision()) return result;
    return transaction(read);
  }

  Future<(int, int)> _revision() async {
    final row = await customSelect(
      'SELECT total_changes() AS writes, data_version FROM pragma_data_version',
    ).getSingle();
    return (row.read<int>('writes'), row.read<int>('data_version'));
  }

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: _migrate,
    onUpgrade: (migrator, from, to) async {
      if (from > to) throw StateError('Unsupported newer database version');
      await _migrate(migrator);
    },
    beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
  );

  // Another engine can finish opening the file before we acquire the writer.
  Future<void> _migrate(Migrator migrator) async {
    // SQLite ignores this pragma inside a transaction during the v1 rebuild.
    await customStatement('PRAGMA foreign_keys = OFF');
    await transaction(() => _migrateLocked(migrator));
  }

  Future<void> _migrateLocked(Migrator migrator) async {
    final row = await customSelect('PRAGMA user_version').getSingle();
    final from = row.read<int>('user_version');
    if (from > schemaVersion) {
      throw StateError('Unsupported newer database version');
    }
    if (from == schemaVersion) return;
    if (from == 0) {
      await migrator.createAll();
      await createHistorySearchSchema(this);
    } else {
      await _upgradeSchema(migrator, from);
    }
    if (from >= 4 && from < 10) {
      await _populateTitleSearch(embeddedNullOnly: true);
    }
    await customStatement(
      'CREATE TABLE IF NOT EXISTS note_import_recovery ('
      'source TEXT PRIMARY KEY NOT NULL, payload TEXT NOT NULL)',
    );
    if (from < 9) await createShortTitleIndex(this);
    await customStatement('PRAGMA user_version = $schemaVersion');
  }

  Future<void> _upgradeSchema(Migrator migrator, int from) async {
    if (from < 12) await _addModelChoices(migrator);
    if (from < 2) {
      await migrator.alterTable(TableMigration(transcriptSegmentsTable));
    }
    if (from < 3 && !await _notesColumnExists('summary_error')) {
      await migrator.addColumn(notesTable, notesTable.summaryError);
    }
    if (from < 4) {
      if (!await _notesColumnExists('title_search')) {
        await migrator.addColumn(notesTable, notesTable.titleSearch);
      }
      await _populateTitleSearch();
      await customStatement(
        'CREATE INDEX IF NOT EXISTS notes_history_order '
        'ON notes (created_at DESC, id DESC)',
      );
    }
    if (from < 5) {
      await migrator.createTable(pendingAudioDeletionsTable);
      await customStatement(
        'CREATE INDEX IF NOT EXISTS notes_audio_path ON notes (audio_path)',
      );
    }
    if (from < 6) {
      await createHistorySearchSchema(this);
    }
    if (from < 7) {
      await migrator.addColumn(notesTable, notesTable.titleIsAiGenerated);
    }
    final lease = await customSelect(
      "SELECT 1 FROM pragma_table_info('pending_audio_deletions') WHERE name = 'reserved_until'",
    ).getSingleOrNull();
    if (lease == null) {
      await migrator.addColumn(
        pendingAudioDeletionsTable,
        pendingAudioDeletionsTable.reservedUntil,
      );
    }
  }

  Future<void> _addModelChoices(Migrator migrator) async {
    final columns = await customSelect('PRAGMA table_info(app_settings)').get();
    final names = columns.map((row) => row.read<String>('name')).toSet();
    for (final column in [
      appSettingsTable.otherAsrModel,
      appSettingsTable.otherSummaryModel,
    ]) {
      if (!names.contains(column.$name)) {
        await migrator.addColumn(appSettingsTable, column);
      }
    }
  }

  Future<bool> _notesColumnExists(String name) async {
    final columns = await customSelect('PRAGMA table_info(notes)').get();
    return columns.any((row) => row.read<String>('name') == name);
  }

  /// Backfills only titles in bounded batches, preserving Dart Unicode casing.
  Future<void> _populateTitleSearch({bool embeddedNullOnly = false}) async {
    String? cursor;
    while (true) {
      final conditions = [
        if (embeddedNullOnly) 'instr(title_search, char(0)) > 0',
        if (cursor != null) 'id > ?',
      ];
      final rows = await customSelect(
        'SELECT id, title FROM notes '
        '${conditions.isEmpty ? '' : 'WHERE ${conditions.join(' AND ')} '}'
        'ORDER BY id LIMIT 128',
        variables: [if (cursor != null) Variable(cursor)],
      ).get();
      if (rows.isEmpty) return;
      for (final row in rows) {
        await customStatement(
          'UPDATE notes SET title_search = ? WHERE id = ?',
          [
            normalizeTitleSearch(row.read<String>('title')),
            row.read<String>('id'),
          ],
        );
      }
      cursor = rows.last.read<String>('id');
    }
  }
}
