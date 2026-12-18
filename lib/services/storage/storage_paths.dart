import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/platform.dart';

/// App-private storage locations for temporary and retained audio.
final class StoragePaths {
  const StoragePaths({required this.supportRoot, required this.cacheRoot});

  final Directory supportRoot;
  final Directory cacheRoot;

  static Future<StoragePaths> create() async {
    final (support, cache) = await (
      getApplicationSupportDirectory(),
      isDesktop ? getApplicationCacheDirectory() : getTemporaryDirectory(),
    ).wait;
    return StoragePaths(supportRoot: support, cacheRoot: cache);
  }

  static const _import = 'audio/import';
  static const _shared = 'shared';
  static const _recording = 'audio/recording';

  /// Narrow the search before opening any directories. The owner must still
  /// check real paths to reject links that escape the candidate directory.
  Future<Directory?> temporaryRootFor(File file) async {
    var name = _candidate(cacheRoot.absolute.path, file.absolute.path);
    if (name == null) {
      // Android can report a canonical path while Flutter uses a cache alias.
      try {
        name = _candidate(
          await cacheRoot.resolveSymbolicLinks(),
          await file.resolveSymbolicLinks(),
        );
      } on FileSystemException {
        return null;
      }
    }
    return name == null ? null : _ensure(cacheRoot, name);
  }

  String? _candidate(String root, String path) {
    final normalized = p.normalize(path);
    for (final name in const [_recording, _shared, _import]) {
      if (p.isWithin(p.join(root, name), normalized)) return name;
    }
    return null;
  }

  Future<Directory> importCacheDir() => _ensure(cacheRoot, _import);

  Future<Directory> sharedCacheDir() => _ensure(cacheRoot, _shared);

  Future<Directory> recordingCacheDir() => _ensure(cacheRoot, _recording);

  // Desktop cache and application data may be on different filesystems.
  // Keep promotion an atomic rename next to the retained directory.
  Future<Directory> retentionStagingDir() =>
      _ensure(isDesktop ? supportRoot : cacheRoot, 'audio/retention-staging');

  Future<Directory> retainedAudioDir() =>
      _ensure(supportRoot, 'audio/retained');

  Future<Directory> _ensure(Directory root, String relativePath) async {
    var directory = root;
    for (final part in p.split(relativePath)) {
      directory = Directory(p.join(directory.path, part));
      final type = await FileSystemEntity.type(
        directory.path,
        followLinks: false,
      );
      if (type == FileSystemEntityType.notFound) {
        await directory.create(recursive: true);
      } else if (type != FileSystemEntityType.directory) {
        throw FileSystemException(
          'Storage path is not a directory',
          directory.path,
        );
      }
    }
    return directory;
  }
}
