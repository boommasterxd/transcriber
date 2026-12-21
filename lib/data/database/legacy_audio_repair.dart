import 'package:drift/drift.dart';

import '../models/audio_ownership.dart';
import '../models/transcript_note.dart';
import 'app_database.dart';

const legacyRecordingMarker = 'legacy_recording_ownership_v1';

/// The old preference import had no ownership flag. Also repair databases that
/// already imported those notes. File inspection never holds SQLite's writer.
Future<void> repairLegacyRecordings(
  AppDatabase database,
  Future<bool> Function(String) ownsRecording,
) async {
  final done = await (database.select(
    database.migrationStateTable,
  )..where((row) => row.key.equals(legacyRecordingMarker))).getSingleOrNull();
  if (done != null) return;
  final notes = database.notesTable;
  Expression<bool> candidates() =>
      notes.source.equals(NoteSource.recording.id) &
      notes.audioOwnership.equals(AudioOwnership.external.id) &
      notes.audioPath.isNotNull();
  String? after;
  const limit = 64;
  while (true) {
    final query = database.selectOnly(notes)
      ..addColumns([notes.id, notes.audioPath])
      ..where(candidates())
      ..orderBy([OrderingTerm.asc(notes.id)])
      ..limit(limit);
    if (after != null) query.where(notes.id.isBiggerThanValue(after));
    final rows = await query.get();
    for (final row in rows) {
      final id = row.read(notes.id)!;
      final path = row.read(notes.audioPath)!;
      if (!await ownsRecording(path)) continue;
      await (database.update(notes)..where(
            (n) => candidates() & n.id.equals(id) & n.audioPath.equals(path),
          ))
          .write(
            NotesTableCompanion(
              audioOwnership: Value(AudioOwnership.retained.id),
            ),
          );
    }
    if (rows.length < limit) break;
    after = rows.last.read(notes.id)!;
  }
  await database
      .into(database.migrationStateTable)
      .insert(
        MigrationStateTableCompanion.insert(
          key: legacyRecordingMarker,
          completedAt: DateTime.now().millisecondsSinceEpoch,
        ),
        mode: InsertMode.insertOrIgnore,
      );
}
