import 'dart:io';
import 'dart:typed_data';

import '../remote/remote_cancellation.dart';
import 'lossless_wave.dart';
import 'recording_limits.dart';
import 'wave_header.dart';

/// A byte range in the original mono PCM16 recording, never a second file.
/// The boundary is in source bytes even if the socket used another rate.
final class RecordingTail {
  const RecordingTail._(this._path, this._start, this._end);

  final String _path;
  final int _start;
  final int _end;
  int get length => RecordingLimits.headerBytes + _end - _start;

  Future<List<Uint8List>?> lossless(
    String path, {
    RemoteCancellation? cancellation,
    FlacTarget target = FlacTarget.inline,
  }) {
    if (path != _path) {
      throw const FormatException('Recording changed before upload');
    }
    return losslessWave(
      path,
      length,
      sourceLength: _end,
      target: target,
      cancellation: cancellation,
    );
  }

  /// Validate the writer's final header before sending any last samples.
  static Future<int> completedLength(
    RandomAccessFile file,
    RecordingLimits limits,
  ) async {
    final end = await file.length();
    final header = await file.read(RecordingLimits.headerBytes);
    if (end > limits.maxBytes ||
        waveDuration(header, end) == null ||
        ByteData.sublistView(header).getUint32(24, Endian.little) != 16000) {
      throw const FormatException('Invalid completed recording');
    }
    return end;
  }

  /// A confirmed prefix can only be reused against a complete, matching WAV.
  static Future<RecordingTail?> inspect(
    String path,
    int start,
    RecordingLimits limits,
  ) async {
    final file = await File(path).open();
    try {
      final end = await completedLength(file, limits);
      if (start < RecordingLimits.headerBytes || start.isOdd || end < start) {
        throw const FormatException('Invalid live recording boundary');
      }
      return start == end ? null : RecordingTail._(path, start, end);
    } finally {
      await file.close();
    }
  }

  Stream<List<int>> openRead(String path) async* {
    if (path != _path) {
      throw const FormatException('Recording changed before upload');
    }
    final file = await File(path).open();
    try {
      if (await completedLength(file, RecordingLimits(_end)) != _end) {
        throw const FormatException('Recording size changed before upload');
      }
      await file.setPosition(_start);
      yield waveHeader(_end - _start, 16000);
      var left = _end - _start;
      while (left > 0) {
        final bytes = await file.read(left.clamp(1, 64 * 1024));
        if (bytes.isEmpty) throw const FormatException('Truncated recording');
        left -= bytes.length;
        yield bytes;
      }
    } finally {
      await file.close();
    }
  }
}
