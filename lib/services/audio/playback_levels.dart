import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audio_decoder/audio_decoder.dart';

import 'pcm_level.dart';
import 'recording_limits.dart';
import 'wave_header.dart';

/// One local player owns the meter. Reading it never delays transport commands.
final class PlaybackLevels {
  PlaybackLevels(this._path, this._duration);

  static const _interval = Duration(milliseconds: 40);
  final String _path;
  final Duration _duration;
  _LevelWindow? _window;
  AudioCancelToken? _pending;
  bool _unavailable = false;

  // The player updates this even when its visible time and fill haven't changed.
  Duration position = Duration.zero;

  bool get unavailable => _unavailable;

  /// Seek by media time, including when a previous window is still loading.
  double? at(Duration time) {
    if (unavailable || time.isNegative) return null;
    final window = _window;
    if (_pending == null && (window == null || window.needsRead(time))) {
      unawaited(_load(time));
    }
    return window?.at(time);
  }

  Future<void> _load(Duration time) async {
    final cancel = _pending = AudioCancelToken();
    try {
      final path = _path;
      if (!File(path).isAbsolute) throw const FormatException();
      final wave = path.toLowerCase().endsWith('.wav')
          ? await Isolate.run(() => _readWave(path, time))
          : null;
      if (cancel.isCancelled) return;
      final result = wave ?? await _decode(cancel);
      if (!cancel.isCancelled) _window = result;
    } catch (_) {
      if (cancel.isCancelled) return;
      // Metering is optional. Leave playback and its position control usable.
      _unavailable = true;
      cancel.cancel();
    } finally {
      _pending = null;
    }
  }

  Future<_LevelWindow> _decode(AudioCancelToken cancel) async {
    if (_duration <= Duration.zero) throw const FormatException();
    // Keep at most 60,000 RMS values, even for long, compressed imports.
    final count = (_duration.inMicroseconds / _interval.inMicroseconds)
        .ceil()
        .clamp(1, 60000);
    final rms = await AudioDecoder.getWaveform(
      _path,
      numberOfSamples: count,
      normalization: WaveformNormalization.absolute,
      cancelToken: cancel,
    ).timeout(const Duration(seconds: 30));
    if (rms.isEmpty) throw const FormatException();
    return _LevelWindow(Duration.zero, _duration, rms, last: true);
  }

  void suspend() => _pending?.cancel();

  void dispose() {
    suspend();
    _unavailable = true;
    _window = null;
  }
}

class _LevelWindow {
  _LevelWindow(this.start, this.length, this.values, {required this.last});

  final Duration start;
  final Duration length;
  final List<double> values;
  final bool last;

  bool needsRead(Duration time) =>
      time < start ||
      (!last && time >= start + length - const Duration(milliseconds: 400));

  double? at(Duration time) {
    final offset = time - start;
    if (offset.isNegative || (!last && offset >= length)) return null;
    final i = offset.inMicroseconds * values.length ~/ length.inMicroseconds;
    return rmsLevel(values[math.min(i, values.length - 1)]);
  }
}

/// Canonical PCM takes can seek straight to the requested samples. This runs
/// off the UI isolate and closes the file before returning any meter values.
_LevelWindow? _readWave(String path, Duration position) {
  final file = File(path).openSync();
  try {
    const headerSize = RecordingLimits.headerBytes;
    const step = PlaybackLevels._interval;
    const window = Duration(seconds: 8);
    final header = file.readSync(headerSize);
    final length = file.lengthSync();
    final duration = waveDuration(header, length);
    if (duration == null) return null;
    final rate = ByteData.sublistView(header).getUint32(24, Endian.little);
    final time = math.min(position.inMicroseconds, duration.inMicroseconds - 1);
    final first = time ~/ step.inMicroseconds;
    int byteOffset(int index) =>
        headerSize + (index * step.inMilliseconds * rate ~/ 1000) * 2;
    final start = byteOffset(first);
    file.setPositionSync(start);
    final count = window.inMilliseconds ~/ step.inMilliseconds;
    final end = math.min(length, byteOffset(first + count));
    final data = file.readSync(end - start);
    if (data.length != end - start) throw const FormatException();
    final values = <double>[];
    var offset = 0;
    while (offset < data.length) {
      final next = byteOffset(first + values.length + 1) - start;
      final limit = math.min(next, data.length);
      values.add(pcmRms(Uint8List.sublistView(data, offset, limit)));
      offset = limit;
    }
    return _LevelWindow(
      step * first,
      step * values.length,
      values,
      last: end == length,
    );
  } finally {
    file.closeSync();
  }
}
