import 'dart:typed_data';

import 'recording_limits.dart';

/// A live recording must have exactly the layout written by our recorder.
Duration? waveDuration(Uint8List header, int fileLength) {
  if (header.length != RecordingLimits.headerBytes) return null;
  return pcmWaveInfo(header, fileLength)?.duration;
}

const waveProbeBytes = 4096;
typedef PcmWaveInfo = ({int offset, int rate, Duration duration});

/// Recognize complete mono PCM16 files with optional metadata before the
/// samples. All other layouts stay with the native decoder.
PcmWaveInfo? pcmWaveInfo(Uint8List prefix, int fileLength) {
  if (prefix.length < RecordingLimits.headerBytes ||
      fileLength <= RecordingLimits.headerBytes ||
      fileLength.isOdd ||
      fileLength - 8 > 0xffffffff) {
    return null;
  }
  final data = ByteData.sublistView(prefix);
  final rate = data.getUint32(24, Endian.little);
  if (rate < 8000 || rate > 192000) return null;
  // The RIFF size includes metadata. Check the entire fixed RIFF + fmt part.
  final expected = waveHeader(fileLength - RecordingLimits.headerBytes, rate);
  for (var i = 0; i < 36; i++) {
    if (prefix[i] != expected[i]) return null;
  }
  final offset = _sampleOffset(data, fileLength);
  if (offset == null) return null;
  // Never round down an audio file just over the provider's duration limit.
  final sampleMicros =
      ((fileLength - offset) ~/ 2) * Duration.microsecondsPerSecond;
  return (
    offset: offset,
    rate: rate,
    duration: Duration(microseconds: (sampleMicros + rate - 1) ~/ rate),
  );
}

int? _sampleOffset(ByteData data, int fileLength) {
  var cursor = 36;
  final limit = data.lengthInBytes.clamp(0, waveProbeBytes);
  while (cursor + 8 <= limit) {
    final id = data.getUint32(cursor);
    final size = data.getUint32(cursor + 4, Endian.little);
    cursor += 8;
    if (id == 0x64617461) {
      // data
      return size > 0 && cursor + size == fileLength ? cursor : null;
    }
    if (id == 0x4c495354) {
      // LIST, only INFO metadata
      if (size < 4 ||
          cursor + 4 > limit ||
          data.getUint32(cursor) != 0x494e464f) {
        return null;
      }
    } else if (id != 0x4a554e4b) {
      // JUNK padding
      return null;
    }
    cursor += size + (size & 1);
  }
  return null;
}

/// PCM16 mono header, shared by streaming capture and buffered dictation.
Uint8List waveHeader(int length, int rate) {
  final header = ByteData(RecordingLimits.headerBytes)
    ..setUint32(0, 0x52494646) // RIFF
    ..setUint32(4, length + 36, Endian.little)
    ..setUint32(8, 0x57415645) // WAVE
    ..setUint32(12, 0x666d7420) // fmt
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, 1, Endian.little)
    ..setUint32(24, rate, Endian.little)
    ..setUint32(28, rate * 2, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little)
    ..setUint32(36, 0x64617461) // data
    ..setUint32(40, length, Endian.little);
  return header.buffer.asUint8List();
}
