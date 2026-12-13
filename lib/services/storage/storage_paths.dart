import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// App-private storage locations for temporary and retained audio.
final class StoragePaths {
  const StoragePaths({required this.supportRoot, required this.cacheRoot});

  final Directory supportRoot;
  final Directory cacheRoot;

  static Future<StoragePaths> create() async {
    final (support, cache) = await (
      getApplicationSupportDirectory(),
      getTemporaryDirectory(),
    ).wait;
    return StoragePaths(supportRoot: support, cacheRoot: cache);
  }

  static const _import = 'audio/import';
  static const _shared = 'shared';
  static const _recording = 'audio/recording';

  /// Narrow the search before opening any directories. The owner must still
  /// check real paths to reject links that escape the candidate directory.
  Future<Directory?> temporaryRootFor(File file) async {
    final path = p.normalize(file.absolute.path);
    for (final name in const [_recording, _shared, _import]) {
      if (p.isWithin(p.join(cacheRoot.absolute.path, name), path)) {
        return _ensure(cacheRoot, name);
      }
    }
    return null;
  }

  Future<Directory> importCacheDir() => _ensure(cacheRoot, _import);

  Future<Directory> sharedCacheDir() => _ensure(cacheRoot, _shared);

  Future<Directory> recordingCacheDir() => _ensure(cacheRoot, _recording);

  Future<Directory> retentionStagingDir() =>
      _ensure(cacheRoot, 'audio/retention-staging');

  Future<Directory> retainedAudioDir() =>
      _ensure(supportRoot, 'audio/retained');

  Future<Directory> _ensure(Directory root, String relativePath) async {
    final directory = Directory(p.join(root.path, relativePath));
    final type = await FileSystemEntity.type(
      directory.path,
      followLinks: false,
    );
    if (type == FileSystemEntityType.notFound) {
      await directory.create(recursive: true);
      return directory;
    }
    if (type != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Storage path is not a directory',
        directory.path,
      );
    }
    return directory;
  }
}
