import 'dart:collection';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../core/platform.dart';
import '../remote/remote_audio_limits.dart';
import 'audio_cache_quota.dart';
import 'audio_cache_scan.dart';
import 'bounded_audio_copy.dart';
import 'desktop_audio_file.dart';
import 'managed_audio_file.dart';
import 'staged_audio_retention.dart';
import 'storage_paths.dart';

export 'staged_audio_retention.dart';

part 'desktop_cache_budget.dart';

/// Owns app-private audio imports, recordings, retained files, and cleanup.
final class AudioCacheManager {
  AudioCacheManager({
    Future<StoragePaths>? paths,
    DateTime Function()? now,
    Uuid? uuid,
    this.maximumFileBytes = 250 * 1024 * 1024,
    this.cacheQuotaBytes = 512 * 1024 * 1024,
    this.temporaryTtl = const Duration(hours: 24),
  }) : _paths = paths ?? StoragePaths.create(),
       _quota = paths == null && !isDesktop ? const AudioCacheQuota() : null,
       _now = now ?? DateTime.now,
       _uuid = uuid ?? const Uuid();

  final Future<StoragePaths> _paths;
  final AudioCacheQuota? _quota;
  final DateTime Function() _now;
  final Uuid _uuid;
  final int maximumFileBytes;
  final int cacheQuotaBytes;
  final Duration temporaryTtl;
  final _activePaths = <String, int>{};
  final _reservations = <String, int>{};
  Future<void> _cacheQueue = Future.value();

  static const supportedExtensions = {
    '.flac',
    '.mp3',
    '.mp4',
    '.mpeg',
    '.mpga',
    '.m4a',
    '.ogg',
    '.opus',
    '.wav',
    '.webm',
  };

  // Prepare only app-owned directories during validation. Never read or copy
  // source bytes until both operations finish. Preserve individual I/O errors.
  Future<T> _checked<T>(Future<void> check, Future<T> directories) async {
    late T result;
    await Future.wait<void>([
      check,
      directories.then((value) {
        result = value;
      }),
    ]);
    return result;
  }

  Future<ManagedAudioFile> registerShared(String path, {String? name}) async {
    final file = File(path);
    final sharedDirectory = await _checked(
      _validateSource(file),
      _paths.then((paths) => paths.sharedCacheDir()),
    );
    if (!await _isWithin(sharedDirectory, file)) {
      throw const FileSystemException('Shared audio is outside app cache');
    }
    await _requireOwnedTemporaryFile(path);
    return ManagedAudioFile(
      path: path,
      ownership: AudioOwnership.temporary,
      displayName: name,
    );
  }

  /// Only the generated copy may enter the temporary-file cleanup boundary.
  Future<String> importDesktopFile(String path) async {
    if (!localAudioPath(path)) {
      throw const FormatException('Expected a local audio file');
    }
    final source = File(path);
    final length = _validateSource(source);
    final directory = await _checked(
      length,
      _paths.then((paths) => paths.sharedCacheDir()),
    );
    final bytes = await length;
    if (bytes > maxRemoteAudioBytes) {
      throw const FileSystemException('Audio file size is not supported');
    }
    final name = '${_uuid.v4()}${_validatedExtension(path)}';
    final target = File(p.join(directory.path, name));
    final original = ManagedAudioFile(
      path: path,
      ownership: AudioOwnership.external,
    );
    markActive(original);
    void Function()? release;
    try {
      release = await _reserveDesktopWrite(target, bytes);
      await target.create(exclusive: true);
      try {
        await copyDesktopAudioWithinLimit(source, target, bytes);
        return target.path;
      } on Object {
        await _tryDeleteQuietly(target);
        rethrow;
      }
    } finally {
      release?.call();
      markInactive(original);
    }
  }

  /// Hold the complete WAV budget until the desktop writer has closed.
  Future<void Function()> reserveDesktopRecording(String path, int bytes) =>
      _reserveDesktopWrite(File(path), bytes);

  Future<String> recordingDestination() async {
    final directory = await (await _paths).recordingCacheDir();
    return p.join(
      directory.path,
      'recording_${_now().millisecondsSinceEpoch}_${_uuid.v4()}.wav',
    );
  }

  Future<ManagedAudioFile> registerRecording(String path) async {
    final file = File(path);
    final directory = await _checked(
      _validateSource(file),
      _paths.then((paths) => paths.recordingCacheDir()),
    );
    if (!await _isWithin(directory, file)) {
      throw const FileSystemException('Recording is outside app cache');
    }
    await _requireOwnedTemporaryFile(path);
    return ManagedAudioFile(path: path, ownership: AudioOwnership.temporary);
  }

  Future<StagedAudioRetention> stageRetention(ManagedAudioFile audio) async {
    final paths = await _paths;
    final [retained, staging] = await _checked(
      validate(audio),
      Future.wait([paths.retainedAudioDir(), paths.retentionStagingDir()]),
    );
    final source = File(audio.path);
    final extension = _validatedExtension(source.path);
    final name = '${_uuid.v4()}$extension';
    final stage = StagedAudioRetention(
      source: source,
      stage: File(p.join(staging.path, name)),
      destination: ManagedAudioFile(
        path: p.join(retained.path, name),
        ownership: AudioOwnership.retained,
      ),
      maximumBytes: maximumFileBytes,
    );
    await stage.prepare();
    return stage;
  }

  void markActive(ManagedAudioFile audio) {
    final key = _canonicalPath(File(audio.path));
    _activePaths[key] = (_activePaths[key] ?? 0) + 1;
  }

  void markInactive(ManagedAudioFile audio) {
    final key = _canonicalPath(File(audio.path));
    final count = _activePaths[key] ?? 0;
    if (count > 1) {
      _activePaths[key] = count - 1;
    } else {
      _activePaths.remove(key);
    }
  }

  bool _isActive(File file) {
    final key = _canonicalPath(file);
    return _activePaths.containsKey(key) || _reservations.containsKey(key);
  }

  /// Validates size, format, and ownership before an upload starts.
  Future<void> validate(ManagedAudioFile audio) async {
    final file = File(audio.path);
    await _validateSource(file);
    if (audio.ownership != AudioOwnership.external &&
        !await _isOwned(file, audio.ownership)) {
      throw const FileSystemException('Audio is outside app-owned storage');
    }
    if (audio.ownership == AudioOwnership.temporary) {
      await _requireOwnedTemporaryFile(audio.path);
    }
  }

  Future<void> _requireOwnedTemporaryFile(String path) async {
    final quota = _quota;
    if (quota != null && !await quota.owns(path)) {
      throw const FileSystemException('Temporary audio is no longer available');
    }
  }

  Future<void> discard(ManagedAudioFile audio) async {
    await tryDiscard(audio);
  }

  /// Deletes app-owned audio when it is no longer active in this engine.
  ///
  /// Returns false when an active audio operation still owns the path. The
  /// caller can keep its durable deletion marker and retry during recovery.
  Future<bool> tryDiscard(ManagedAudioFile audio) async {
    if (audio.ownership == AudioOwnership.external) return true;
    final file = File(audio.path);
    if (_isActive(file)) return false;
    final quota = _quota;
    if (quota != null && audio.ownership == AudioOwnership.temporary) {
      return quota.discard(audio.path);
    }
    if (!await file.exists()) return true;
    if (!await _isOwned(file, audio.ownership)) return false;
    if (_isActive(file)) return false;
    return _tryDeleteQuietly(file);
  }

  Future<void> deleteRetainedPath(String? path) async {
    await tryDeleteRetainedPath(path);
  }

  /// Attempts to delete a retained file without blocking an active operation.
  Future<bool> tryDeleteRetainedPath(String? path) async {
    if (path == null) return true;
    return tryDiscard(
      ManagedAudioFile(path: path, ownership: AudioOwnership.retained),
    );
  }

  Future<void> cleanup({bool enforceQuota = true}) async {
    final paths = await _paths;
    final now = _now();
    final expiry = now.subtract(temporaryTtl);
    try {
      final quota = _quota;
      if (quota != null) {
        await quota.cleanup(enforceQuota: enforceQuota);
      } else {
        await _serializeCache(
          () => _trimDesktopCache(
            paths,
            expiry,
            limit: enforceQuota ? cacheQuotaBytes : null,
          ),
        );
      }
    } finally {
      await for (final file in scanAudioCache([
        await paths.retentionStagingDir(),
      ])) {
        if (file.modified.isBefore(expiry)) await _deleteCacheEntry(file);
      }
    }
  }

  Future<int> _validateSource(File file) async {
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type != FileSystemEntityType.file) {
      throw FileSystemException('Audio file does not exist', file.path);
    }
    _validatedExtension(file.path);
    final size = await file.length();
    if (size <= 0 || size > maximumFileBytes) {
      throw FileSystemException('Audio file size is not supported', file.path);
    }
    return size;
  }

  String _validatedExtension(String path) {
    final extension = p.extension(path).toLowerCase();
    if (!supportedExtensions.contains(extension)) {
      throw ArgumentError.value(path, 'path', 'Unsupported audio format');
    }
    return extension;
  }

  static final _legacyName = RegExp(r'^rec_[0-9]{13}\.wav$');
  static final _legacySharedName = RegExp(r'^[0-9]{13}_.+$');
  static final _sharedUuidPrefix = RegExp(
    r'^[0-9]{13}_[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}_',
    caseSensitive: false,
  );

  /// Recognizes the exact path used by the v1.3.3 private WAV recorder.
  Future<bool> ownsLegacyRecording(String path) async {
    final name = p.basename(path);
    if (!p.isAbsolute(path) || !_legacyName.hasMatch(name)) return false;
    final support = (await _paths).supportRoot.path;
    final directory = p.join(support, 'audio');
    if (path != p.join(directory, name)) return false;
    return await _isDirectoryWithoutFollowingLinks(support) &&
        await _isDirectoryWithoutFollowingLinks(directory) &&
        await FileSystemEntity.type(path, followLinks: false) ==
            FileSystemEntityType.file;
  }

  Future<bool> ownsLegacySharedAudio(String path) async {
    final name = p.basename(path);
    if (!_legacySharedName.hasMatch(name) || _sharedUuidPrefix.hasMatch(name)) {
      return false;
    }
    final cache = (await _paths).cacheRoot.path;
    final directory = p.join(cache, 'shared');
    return p.isAbsolute(path) &&
        path == p.join(directory, name) &&
        await _isDirectoryWithoutFollowingLinks(cache) &&
        await _isDirectoryWithoutFollowingLinks(directory) &&
        await FileSystemEntity.type(path, followLinks: false) ==
            FileSystemEntityType.file;
  }

  Future<bool> _isDirectoryWithoutFollowingLinks(String path) async =>
      await FileSystemEntity.type(path, followLinks: false) ==
      FileSystemEntityType.directory;

  Future<bool> _isOwned(File file, AudioOwnership ownership) async {
    final paths = await _paths;
    if (ownership == AudioOwnership.retained) {
      if (await ownsLegacyRecording(file.path)) return true;
      if (await ownsLegacySharedAudio(file.path)) return true;
      final root = p.join(paths.supportRoot.path, 'audio', 'retained');
      if (p.dirname(file.path) != root || p.normalize(file.path) != file.path) {
        return false;
      }
      return await _isDirectoryWithoutFollowingLinks(p.dirname(root)) &&
          await _isDirectoryWithoutFollowingLinks(root) &&
          await FileSystemEntity.type(file.path, followLinks: false) ==
              FileSystemEntityType.file;
    }
    final root = await paths.temporaryRootFor(file);
    return root != null && await _isWithin(root, file);
  }

  Future<bool> _isWithin(Directory root, File file) async {
    try {
      final [resolvedRoot, resolvedFile] = await Future.wait([
        root.resolveSymbolicLinks(),
        file.resolveSymbolicLinks(),
      ]);
      return p.isWithin(p.normalize(resolvedRoot), p.normalize(resolvedFile));
    } on FileSystemException {
      return false;
    }
  }

  String _canonicalPath(FileSystemEntity entity) =>
      p.normalize(entity.absolute.path);

  Future<bool> _deleteCacheEntry(AudioCacheEntry entry) async {
    if (_isActive(entry.file)) return false;
    return _tryDeleteQuietly(entry.file);
  }

  Future<bool> _tryDeleteQuietly(File file) async {
    try {
      // Dispatch immediately after the lease check. An extra existence
      // probe would allow another operation to claim the file in between.
      await file.delete();
      return true;
    } on PathNotFoundException {
      return true;
    } on FileSystemException {
      // Cleanup is best-effort; the next startup pass retries stale files.
      return false;
    }
  }
}
