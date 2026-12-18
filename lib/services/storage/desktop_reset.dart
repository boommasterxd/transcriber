import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/database/legacy_preferences_migrator.dart';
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
  static const _pending = 'reset.confirmed.v1';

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
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool(_pending, true)) {
      throw StateError('Could not record reset');
    }
  }

  Future<void> resume() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.get(_pending) != true) return;
    final roots = await paths();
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
    // Flutter preferences belong to this app, including legacy recovery data.
    // The confirmation marker must disappear last.
    if (!await prefs.clear()) {
      await prefs.reload();
      throw StateError('Could not clear preferences');
    }
  }

  Future<void> _eraseDatabase(Directory root) async {
    await _checkRoot(root);
    for (final suffix in ['', '-journal', '-wal', '-shm']) {
      final file = File(p.join(root.path, 'transcriber.sqlite$suffix'));
      final type = await FileSystemEntity.type(file.path, followLinks: false);
      if (type == FileSystemEntityType.notFound) continue;
      if (type != FileSystemEntityType.file) {
        throw const FileSystemException('Unexpected database path');
      }
      await file.delete();
    }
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
