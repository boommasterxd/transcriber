import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transcriber/app_bootstrap.dart';
import 'package:transcriber/data/database/app_database.dart';
import 'package:transcriber/data/database/legacy_audio_repair.dart';
import 'package:transcriber/data/models/audio_ownership.dart';
import 'package:transcriber/data/models/transcript_note.dart';
import 'package:transcriber/data/repositories/notes_repository.dart';
import 'package:transcriber/services/storage/audio_cache_manager.dart';
import 'package:transcriber/services/storage/storage_paths.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'bootstrap repairs imported recordings and preserves external audio',
    () async {
      final root = await Directory.systemTemp.createTemp('legacy-audio-');
      addTearDown(() => root.delete(recursive: true));
      final support = Directory(p.join(root.path, 'support'));
      final audio = await Directory(p.join(support.path, 'audio'))
          .create(recursive: true);
      final owned = await File(p.join(audio.path, 'rec_1712345678901.wav'))
          .writeAsBytes([1]);
      final external = await File(p.join(root.path, 'rec_1712345678902.wav'))
          .writeAsBytes([2]);
      final linked = await Link(p.join(audio.path, 'rec_1712345678903.wav'))
          .create(external.path);
      final imported = await File(p.join(audio.path, 'rec_1712345678904.wav'))
          .writeAsBytes([4]);
      final notes = [
        _legacyNote('owned', owned.path),
        _legacyNote('external', external.path),
        _legacyNote('linked', linked.path),
        {..._legacyNote('file', imported.path), 'source': 'file'},
      ];
      SharedPreferences.setMockInitialValues({'notes': jsonEncode(notes)});
      FlutterSecureStorage.setMockInitialValues({});
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final files = AudioCacheManager(
        paths: Future.value(
          StoragePaths(
            supportRoot: support,
            cacheRoot: Directory(p.join(root.path, 'cache')),
          ),
        ),
      );
      await loadAppBootstrap(
        database: database,
        preferences: await SharedPreferences.getInstance(),
        cacheManager: files,
      );

      final repository = NotesRepository(database);
      for (final note in notes) {
        await repository.remove(note['id']! as String);
      }
      expect(await repository.pendingAudioDeletionPaths(), [owned.path]);
      expect(
        await repository.tryProcessPendingAudioDeletion(
          owned.path,
          files.tryDeleteRetainedPath,
        ),
        isTrue,
      );
      expect(await owned.exists(), isFalse);
      expect(await files.tryDeleteRetainedPath(linked.path), isFalse);
      expect(await external.readAsBytes(), [2]);
      expect(await linked.exists(), isTrue);
      expect(await imported.readAsBytes(), [4]);
    },
  );

  test(
    'repair reaches previously stored recordings after a full page',
    () async {
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final repository = NotesRepository(database);
      await repository.saveAll([
        for (var index = 0; index < 64; index++)
          TranscriptNote.fromJson(_legacyNote('a-$index', '/external.wav')),
        TranscriptNote.fromJson(_legacyNote('z', '/legacy.wav')),
      ]);

      await repairLegacyRecordings(
        database,
        (path) async => path == '/legacy.wav',
      );
      expect(
        (await repository.findById('z'))?.audioOwnership,
        AudioOwnership.retained,
      );
      expect(
        (await repository.findById('a-0'))?.audioOwnership,
        AudioOwnership.external,
      );
      await repairLegacyRecordings(
        database,
        (_) async => fail('Completed repair must skip filesystem inspection'),
      );
    },
  );
}

Map<String, Object> _legacyNote(String id, String path) => {
  'id': id,
  'createdAt': '2024-04-05T00:00:00Z',
  'source': 'recording',
  'audioPath': path,
};
