import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/database/legacy_preferences_migrator.dart';
import '../../data/repositories/read_preferences.dart';
import '../../data/repositories/settings_repository.dart';
import '../desktop/desktop_host.dart';
import '../desktop/paste_grant.dart';
import 'audio_cache_manager.dart';
import 'storage_paths.dart';

/// Runs only with the desktop database closed. Finish interrupted erasure
/// before opening Drift or importing any previous preferences.
final class DesktopReset {
  const DesktopReset({
    this.paths = StoragePaths.create,
    this.secure = const FlutterSecureStorage(),
    this.disableLogin = _disableLogin,
  });

  final Future<StoragePaths> Function() paths;
  final FlutterSecureStorage secure;
  final Future<void> Function() disableLogin;
  static const _legacyPending = 'reset.confirmed.v1';
  static const _pending = 'reset.confirmed';

  static Future<void> _disableLogin() async {
    final status = await DesktopHost.channel.invokeMethod<String>(
      'autostart',
      false,
    );
    if (status != 'off' && status != 'external') {
      throw StateError('Could not disable login start');
    }
  }

  Future<void> begin() async {
    final root = (await paths()).supportRoot;
    await _checkRoot(root);
    await _markPending(File(p.join(root.path, _pending)));
  }

  Future<void> resume() async {
    final roots = await paths();
    await _checkRoot(roots.supportRoot);
    final marker = File(p.join(roots.supportRoot.path, _pending));
    final preferences = File(
      p.join(roots.supportRoot.path, 'shared_preferences.json'),
    );
    final hasPreferences = await _regularFileExists(preferences);
    final legacyPrefs = await _recoverLegacyMarker(marker);
    if (!await _regularFileExists(marker)) return;
    await disableLogin();
    for (final key in [
      ...SettingsRepository.storageKeys,
      if (Platform.isLinux) pasteGrantKey,
      ...LegacyPreferencesMigrator.obsoleteCredentialKeys,
    ]) {
      await secure.delete(key: key);
      if (await secure.containsKey(key: key)) {
        throw StateError('Could not clear secure storage');
      }
    }
    await _eraseAudio(roots);
    await _eraseDatabase(roots.supportRoot);
    // The legacy check can have initialized the plugin on this launch.
    if (legacyPrefs != null && !await legacyPrefs.clear()) {
      throw StateError('Could not clear preferences');
    }
    if (hasPreferences) await preferences.delete();
    await marker.delete();
  }

  Future<SharedPreferences?> _recoverLegacyMarker(File marker) async {
    if (await _regularFileExists(marker)) return null;
    final prefs = await readPreferences();
    if (prefs?.get(_legacyPending) != true) return null;
    await _markPending(marker);
    return prefs;
  }

  Future<void> _markPending(File marker) async {
    // Existence records confirmation without rewriting the preferences file.
    if (!await _regularFileExists(marker)) {
      await marker.create(exclusive: true);
    }
  }

  Future<void> _eraseDatabase(Directory root) async {
    for (final suffix in ['', '-journal', '-wal', '-shm']) {
      final file = File(p.join(root.path, 'transcriber.sqlite$suffix'));
      if (await _regularFileExists(file)) await file.delete();
    }
  }

  Future<bool> _regularFileExists(File file) async {
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) return false;
    if (type != FileSystemEntityType.file) {
      throw const FileSystemException('Unexpected reset path');
    }
    return true;
  }

  Future<void> _checkRoot(Directory root) async {
    if (!p.isAbsolute(root.path) ||
        p.dirname(root.path) == root.path ||
        await FileSystemEntity.type(root.path, followLinks: false) !=
            FileSystemEntityType.directory) {
      throw const FileSystemException('Invalid app directory');
    }
  }

  Future<void> _eraseAudio(StoragePaths roots) async {
    await _checkRoot(roots.supportRoot);
    await _checkRoot(roots.cacheRoot);
    // StoragePaths checks each directory component without following links.
    for (final resolve in [
      roots.sharedCacheDir,
      roots.importCacheDir,
      roots.recordingCacheDir,
      roots.retentionStagingDir,
      roots.retainedAudioDir,
    ]) {
      final directory = await resolve();
      await for (final entry in directory.list(followLinks: false)) {
        if (entry is File && _managedAudio(entry.path)) await entry.delete();
      }
    }
    final cache = AudioCacheManager(paths: Future.value(roots));
    final legacy = Directory(p.join(roots.supportRoot.path, 'audio'));
    await for (final entry in legacy.list(followLinks: false)) {
      if (entry is File && await cache.ownsLegacyRecording(entry.path)) {
        await entry.delete();
      }
    }
  }

  static final _name = RegExp(
    r'^(?:recording_[0-9]+_)?[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$',
  );

  bool _managedAudio(String path) {
    final name = path.endsWith('.partial') ? p.withoutExtension(path) : path;
    return AudioCacheManager.supportedExtensions.contains(
          p.extension(name).toLowerCase(),
        ) &&
        _name.hasMatch(p.basenameWithoutExtension(name));
  }
}
