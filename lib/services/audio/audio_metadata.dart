import 'dart:async';

import 'package:flutter/services.dart';

/// Probes the duration of an audio file without playing it.
class AudioMetadata {
  const AudioMetadata();

  static const _cache = MethodChannel('app/audio_cache');

  Future<Duration?> duration(String path) async {
    try {
      final millis = await _cache
          .invokeMethod<Object?>('durationMillis', path)
          .timeout(const Duration(seconds: 10));
      return millis is int && millis > 0
          ? Duration(milliseconds: millis)
          : null;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    } on TimeoutException {
      return null;
    }
  }
}
