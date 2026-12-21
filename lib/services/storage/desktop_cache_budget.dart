part of 'audio_cache_manager.dart';

extension _DesktopCacheBudget on AudioCacheManager {
  // Only admission and eviction need to be serialized. A slow copy or a
  // paused recording holds its budget without blocking other cache users.
  Future<T> _serializeCache<T>(Future<T> Function() action) {
    final result = _cacheQueue.then((_) => action());
    _cacheQueue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<void Function()> _reserveDesktopWrite(File target, int bytes) =>
      _serializeCache(() async {
        final key = _canonicalPath(target);
        final limit = cacheQuotaBytes - bytes;
        if (bytes <= 0 ||
            limit < 0 ||
            _isActive(target) ||
            await target.exists()) {
          throw const FileSystemException('Cannot reserve audio cache space');
        }
        final paths = await _paths;
        final fits = await _trimDesktopCache(
          paths,
          _now().subtract(temporaryTtl),
          limit: limit,
        );
        if (!fits) throw const FileSystemException('Audio cache is full');
        _reservations[key] = bytes;
        var released = false;
        return () {
          if (released) return;
          released = true;
          _reservations.remove(key);
        };
      });

  Future<bool> _trimDesktopCache(
    StoragePaths paths,
    DateTime expiry, {
    required int? limit,
  }) async {
    final directories = await Future.wait([
      paths.importCacheDir(),
      paths.sharedCacheDir(),
      paths.recordingCacheDir(),
    ]);
    // A writer may finish mid-scan. Charge its full reservation for this
    // pass and omit its partially written file, even after release.
    final pending = Map.of(_reservations);
    final reserved = pending.values.fold<int>(0, (sum, bytes) => sum + bytes);
    if (limit != null && reserved > limit) return false;
    AudioCacheEntry? cursor;
    while (true) {
      final page = limit == null ? null : _EvictionPage(cursor);
      final used = await _scanDesktopPage(directories, expiry, pending, page);
      var total = reserved + used;
      if (page == null || limit == null || total <= limit) return true;
      for (final entry in page.oldest) {
        if (await _deleteCacheEntry(entry)) total -= entry.size;
        if (total <= limit) return true;
      }
      if (!page.hasMore) return false;
      // Advance over failed deletes and files claimed during the scan too.
      cursor = page.oldest.last;
    }
  }

  Future<int> _scanDesktopPage(
    List<Directory> directories,
    DateTime expiry,
    Map<String, int> pending,
    _EvictionPage? page,
  ) async {
    var used = 0;
    await for (final entry in scanAudioCache(directories)) {
      final key = _canonicalPath(entry.file);
      if (pending.containsKey(key)) continue;
      if (entry.modified.isBefore(expiry)) {
        if (page?._cursor == null && await _deleteCacheEntry(entry)) continue;
      } else if (!_activePaths.containsKey(key)) {
        page?.consider(entry);
      }
      used += entry.size;
    }
    return used;
  }
}

final class _EvictionPage {
  _EvictionPage(this._cursor);

  final AudioCacheEntry? _cursor;
  final oldest = SplayTreeSet<AudioCacheEntry>(_compare);
  bool hasMore = false;

  static int _compare(AudioCacheEntry a, AudioCacheEntry b) {
    final byTime = a.modified.compareTo(b.modified);
    return byTime != 0 ? byTime : a.file.path.compareTo(b.file.path);
  }

  void consider(AudioCacheEntry entry) {
    final cursor = _cursor;
    if (cursor != null && _compare(entry, cursor) <= 0) return;
    if (oldest.length == audioCacheBatchSize) {
      hasMore = true;
      if (_compare(entry, oldest.last) >= 0) return;
      oldest.remove(oldest.last);
    }
    oldest.add(entry);
  }
}
