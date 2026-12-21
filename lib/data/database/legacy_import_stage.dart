import 'package:drift/drift.dart';

import '../repositories/notes_repository.dart';
import 'app_database.dart';
import 'legacy_notes_decoder.dart';
import 'legacy_audio_repair.dart';

/// Durable batches stay invisible to readers until the import marker commits.
final class LegacyImportStage {
  LegacyImportStage(this.db, this.marker);

  final AppDatabase db;
  final String marker;
  static const _tables = [
    'notes',
    'note_points',
    'note_todos',
    'transcript_segments',
  ];

  Future<bool> _finished() async =>
      await (db.select(
        db.migrationStateTable,
      )..where((row) => row.key.equals(marker))).getSingleOrNull() !=
      null;

  // Rebuild unpublished batches when derived data changes, even if the
  // original JSON is identical. Version 10 normalizes NUL in title keys.
  String _source(LegacyNotes notes) => 'v10:${notes.fingerprint}';

  Future<int?> _progress(LegacyNotes notes) async {
    final row = await db
        .customSelect(
          'SELECT completed FROM legacy_progress WHERE source = ?',
          variables: [Variable(_source(notes))],
        )
        .getSingleOrNull();
    return row?.read<int>('completed');
  }

  Future<int?> _start(LegacyNotes notes) async {
    if (await _finished()) return null;
    await db.customStatement(
      'CREATE TABLE IF NOT EXISTS legacy_progress '
      '(source TEXT PRIMARY KEY, completed INTEGER NOT NULL)',
    );
    final offset = await _progress(notes);
    if (offset != null) return offset;
    await db.customStatement('DELETE FROM legacy_progress');
    for (final table in _tables) {
      await db.customStatement('DROP TABLE IF EXISTS legacy_stage_$table');
      await db.customStatement(
        'CREATE TABLE legacy_stage_$table AS SELECT * FROM $table WHERE 0',
      );
    }
    await db.customStatement('INSERT INTO legacy_progress VALUES (?, 0)', [
      _source(notes),
    ]);
    return 0;
  }

  Future<void> prepare(LegacyNotes notes) async {
    final start = await db.transaction(() => _start(notes));
    if (start == null) return;
    var offset = start;
    final repository = NotesRepository(db);
    await for (final batch in notes.batches(start)) {
      final end = offset + batch.length;
      final done = await db.transaction(() async {
        if (await _finished()) return true;
        final current = await _progress(notes);
        if (current == null || current < offset) {
          throw StateError('Legacy source changed during import');
        }
        if (current >= end) return false;
        await repository.stageLegacyBatch(batch.sublist(current - offset));
        await db.customStatement('UPDATE legacy_progress SET completed = ?', [
          end,
        ]);
        return false;
      });
      if (done) return;
      offset = end;
    }
  }

  /// Called under the same writer lock as settings and completion markers.
  Future<void> publish(LegacyNotes notes) async {
    if (await _progress(notes) != notes.count) {
      throw StateError('Incomplete legacy snapshot');
    }
    if (notes.count > 0) {
      await _excludeConflicts(notes);
      // A desktop launch with unreadable preferences can already have
      // completed the ownership repair before the delayed import.
      await (db.delete(
        db.migrationStateTable,
      )..where((row) => row.key.equals(legacyRecordingMarker))).go();
    }
    for (final table in _tables) {
      await db.customStatement(
        'INSERT INTO $table SELECT * FROM legacy_stage_$table',
      );
      await db.customStatement('DROP TABLE legacy_stage_$table');
    }
    await db.customStatement('DROP TABLE legacy_progress');
  }

  // Decide conflicts inside the publication transaction, including rows
  // staged before an interrupted launch. Never attach old children to a
  // current parent, even when their positions are still unoccupied.
  Future<void> _excludeConflicts(LegacyNotes notes) async {
    var cursor = 0;
    while (true) {
      final rows = await db
          .customSelect(
            'SELECT rowid, id FROM legacy_stage_notes WHERE rowid > ? '
            'AND id IN (SELECT id FROM notes) ORDER BY rowid LIMIT 128',
            variables: [Variable(cursor)],
          )
          .get();
      if (rows.isEmpty) break;
      for (final row in rows) {
        final id = row.read<String>('id');
        await db.customStatement(
          'INSERT INTO note_import_recovery (source, payload) VALUES (?, ?)',
          ['conflict:$id', notes.original(id)],
        );
      }
      cursor = rows.last.read<int>('rowid');
    }
    if (cursor == 0) return;
    for (final table in _tables) {
      final key = table == 'notes' ? 'id' : 'note_id';
      await db.customStatement(
        'DELETE FROM legacy_stage_$table WHERE $key IN (SELECT id FROM notes)',
      );
    }
  }
}
