import 'dart:math' as math;
import 'dart:typed_data';

/// Match Android's PcmLevelMeter. A single loud sample should not lift
/// the whole waveform when the surrounding audio is quiet.
double pcmLevel(Uint8List bytes) => rmsLevel(pcmRms(bytes));

double pcmRms(Uint8List bytes) {
  final count = bytes.length ~/ 2;
  final data = ByteData.sublistView(bytes);
  var energy = 0;
  for (var i = 0; i < count; i++) {
    final sample = data.getInt16(i * 2, Endian.little);
    energy += sample * sample;
  }
  return count == 0 ? 0 : math.sqrt(energy / count) / 32767;
}

/// Scale absolute RMS to the same -45…0 dBFS range for playback and capture.
double rmsLevel(double rms) {
  if (rms <= 0 || !rms.isFinite) return .05;
  final db = 20 * math.log(rms) / math.ln10;
  return ((db + 45) / 45).clamp(.05, 1.0);
}
