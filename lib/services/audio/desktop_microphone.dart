import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:record/record.dart';

import 'linux_microphone.dart';

/// A desktop app may be recording a note when a global shortcut arrives.
final class DesktopMicrophone {
  DesktopMicrophone(this._recorder);

  final AudioRecorder _recorder;
  LinuxMicrophone? _linux;
  static DesktopMicrophone? _owner;

  Future<Stream<Uint8List>> start(int rate) async {
    if (_owner != null) throw StateError('Microphone already in use');
    _owner = this;
    try {
      if (Platform.isLinux) {
        final input = _linux = LinuxMicrophone(rate);
        return await input.start();
      }
      if (!await _recorder.hasPermission()) {
        throw StateError('Microphone unavailable');
      }
      return await _recorder.startStream(
        RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: rate,
          numChannels: 1,
          streamBufferSize: rate ~/ 10,
        ),
      );
    } on Object {
      await stop();
      rethrow;
    }
  }

  Future<void> pause() => _linux?.pause() ?? _recorder.pause();
  Future<void> resume() => _linux?.resume() ?? _recorder.resume();

  Future<void> stop() async {
    if (_owner != this) return;
    try {
      if (_linux case final input?) {
        await input.stop();
      } else {
        await _recorder.stop();
      }
    } finally {
      if (_owner == this) _owner = null;
    }
  }
}

/// Match Android's PcmLevelMeter. A single loud sample should not lift
/// the whole waveform when the surrounding audio is quiet.
double pcmLevel(Uint8List bytes) {
  final count = bytes.length ~/ 2;
  final data = ByteData.sublistView(bytes);
  var energy = 0;
  for (var i = 0; i < count; i++) {
    final sample = data.getInt16(i * 2, Endian.little);
    energy += sample * sample;
  }
  if (energy == 0) return .05;
  final rms = math.sqrt(energy / count) / 32767;
  final db = 20 * math.log(rms) / math.ln10;
  return ((db + 45) / 45).clamp(.05, 1.0);
}
