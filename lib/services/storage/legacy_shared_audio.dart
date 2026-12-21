import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../../data/database/app_database.dart';
import '../../data/repositories/notes_repository.dart';
import 'audio_cache_manager.dart';
import 'managed_audio_file.dart';
import 'pending_audio_deletion_recovery.dart';

/// Move v1.3.3 share copies out of disposable Android cache.
Future<void> repairLegacySharedAudio(
  AppDatabase database,
  AudioCacheManager cache,
) async {
  const marker = 'legacy_shared_audio_v1';
  final markers = database.migrationStateTable;
  final previous = await (database.select(
    markers,
  )..where((row) => row.key.equals(marker))).getSingleOrNull();
  if (previous != null) return;

  final notes = NotesRepository(database);
  final recovery = PendingAudioDeletionRecovery(notes, cache);
  String? after;
  var complete = true;
  while (true) {
    final paths = await notes.legacySharedPaths(after);
    if (paths.isEmpty) break;
    for (final path in paths) {
      try {
        await _repairPath(notes, cache, recovery, path);
      } on FileSystemException {
        complete = false;
      }
    }
    after = paths.last;
  }
  if (complete) {
    await database
        .into(markers)
        .insert(
          MigrationStateTableCompanion.insert(
            key: marker,
            completedAt: DateTime.now().millisecondsSinceEpoch,
          ),
          mode: InsertMode.insertOrIgnore,
        );
  }
}

Future<void> _repairPath(
  NotesRepository notes,
  AudioCacheManager cache,
  PendingAudioDeletionRecovery recovery,
  String path,
) async {
  if (!await cache.ownsLegacySharedAudio(path)) return;
  final extension = p.extension(path).toLowerCase();
  final bytes = await File(path).length();
  if (!AudioCacheManager.supportedExtensions.contains(extension) ||
      bytes == 0 ||
      bytes > cache.maximumFileBytes) {
    // Keep ownership for deletion even when a bounded copy cannot move it.
    await notes.markLegacySharedAudioRetained(path);
    return;
  }

  final staged = await cache.stageRetention(
    ManagedAudioFile(path: path, ownership: AudioOwnership.retained),
  );
  try {
    await notes.moveLegacySharedAudio(
      path,
      staged.destination.path,
      staged.promote,
    );
  } finally {
    await staged.discardStage();
  }
  await recovery.finalize(path);
}
