import 'dart:typed_data';

import 'recording_limits.dart';

/// Skip decoder startup only for an exact, complete mono PCM16 container.
/// Other layouts, extra chunks and inconsistent lengths need a native probe.
Duration? waveDuration(Uint8List header, int fileLength) {
  final bytes = fileLength - RecordingLimits.headerBytes;
  if (header.length != RecordingLimits.headerBytes ||
      bytes <= 0 ||
      bytes.isOdd ||
      bytes > 0xffffffff - 36) {
    return null;
  }
  final rate = ByteData.sublistView(header).getUint32(24, Endian.little);
  if (rate < 8000 || rate > 192000) return null;
  final expected = waveHeader(bytes, rate);
  for (var i = 0; i < expected.length; i++) {
    if (header[i] != expected[i]) return null;
  }
  // Never round down an audio file just over the provider's duration limit.
  final sampleMicros = (bytes ~/ 2) * Duration.microsecondsPerSecond;
  return Duration(microseconds: (sampleMicros + rate - 1) ~/ rate);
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
