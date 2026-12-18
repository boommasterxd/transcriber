import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../../core/platform.dart';
import 'detail_audio_playback.dart';
import 'recording_limits.dart';
import 'wave_header.dart';

/// Probes the duration of an audio file without playing it.
class AudioMetadata {
  const AudioMetadata();

  static const _cache = MethodChannel('app/audio_cache');

  Future<Duration?> duration(String path) async {
    try {
      if (path.toLowerCase().endsWith('.wav')) {
        final duration = await _waveDuration(File(path));
        if (duration != null) return duration;
      }
      if (isDesktop) {
        final player = DesktopAudioPlayer();
        try {
          return await player.load(path).timeout(const Duration(seconds: 10));
        } finally {
          await player.dispose();
        }
      }
      final millis = await _cache
          .invokeMethod<Object?>('durationMillis', path)
          .timeout(const Duration(seconds: 10));
      return millis is int && millis > 0
          ? Duration(milliseconds: millis)
          : null;
    } on Exception {
      // Unsupported codecs and missing metadata do not block transcription.
      return null;
    }
  }

  Future<Duration?> _waveDuration(File file) async {
    if (!file.isAbsolute) return null;
    try {
      final handle = await file.open();
      try {
        final header = await handle.read(RecordingLimits.headerBytes);
        return waveDuration(header, await handle.length());
      } finally {
        await handle.close();
      }
    } on FileSystemException {
      return null;
    }
  }
}
