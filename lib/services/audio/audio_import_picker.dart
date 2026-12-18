import 'dart:io';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../core/platform.dart';
import '../../data/models/audio_import_selection.dart';
import '../desktop/desktop_host.dart';
import '../storage/audio_cache_manager.dart';

class AudioImportPickerService {
  AudioImportPickerService({AudioCacheManager? cacheManager})
    : _cache = cacheManager;

  final AudioCacheManager? _cache;
  static const _channel = MethodChannel('app/audio_import');

  bool _recoveryAttempted = false;
  bool _liveRequested = false;
  bool _picking = false;

  bool get recoverySuperseded => _liveRequested;

  Future<AudioImportSelection?> recoverInterruptedPick() async {
    if (isDesktop || _recoveryAttempted || _liveRequested) return null;
    _recoveryAttempted = true;
    try {
      return await _select('recoverInterruptedPick');
    } on MissingPluginException {
      return null;
    }
  }

  Future<AudioImportSelection?> pick() async {
    if (_picking) return null;
    _liveRequested = true;
    _picking = true;
    try {
      if (!isDesktop) return await _select('pick');
      final path = await _desktopPath();
      return path == null ? null : await openDesktopFile(path);
    } finally {
      _picking = false;
    }
  }

  Future<String?> _desktopPath() async {
    final extensions = [
      for (final ext in AudioCacheManager.supportedExtensions) ext.substring(1),
    ];
    if (Platform.isLinux) {
      return DesktopHost.channel.invokeMethod<String>('importLocation', {
        'extensions': extensions,
      });
    }
    final file = await FileSelectorPlatform.instance.openFile(
      acceptedTypeGroups: [XTypeGroup(label: 'Audio', extensions: extensions)],
    );
    return file?.path;
  }

  Future<AudioImportSelection> openDesktopFile(
    String path, {
    bool shared = false,
  }) async => AudioImportSelection(
    path: await (_cache ?? AudioCacheManager()).importDesktopFile(path),
    // Keep the label out of the private path and the provider upload.
    fileName: p.basename(path).replaceAll(_controlCharacters, '').trim(),
    shared: shared,
  );

  static final _controlCharacters = RegExp(
    r'[\x00-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069]',
  );

  Future<AudioImportSelection?> _select(String method) async {
    final result = await _channel.invokeMethod<Object?>(method);
    if (result == null) return null;
    if (result case {'path': final String path, 'fileName': final String name}
        when p.isAbsolute(path) &&
            name.trim().isNotEmpty &&
            name == p.basename(name) &&
            !name.contains('\\')) {
      return AudioImportSelection(path: path, fileName: name);
    }
    throw const FormatException('Invalid cached audio selection');
  }
}
