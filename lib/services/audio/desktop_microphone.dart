import 'package:flutter/foundation.dart';
import 'package:record/record.dart';

import 'linux_microphone.dart';

/// A desktop app may be recording a note when a global shortcut arrives.
final class DesktopMicrophone {
  DesktopMicrophone(AudioRecorder Function() recorder)
    : _recorder = defaultTargetPlatform == TargetPlatform.windows
          ? recorder()
          : null {
    // Prepare the Windows plugin while the editor or WAV file is being
    // checked. No prompt, stream or device access until start is accepted.
    _ready = _recorder
        ?.hasPermission(request: false)
        .onError((Object _, StackTrace _) => false);
  }

  final AudioRecorder? _recorder;
  Future<bool>? _ready;
  LinuxMicrophone? _linux;
  static DesktopMicrophone? _owner;

  Future<Stream<Uint8List>> start(int rate) async {
    if (_owner != null) throw StateError('Microphone already in use');
    _owner = this;
    try {
      final recorder = _recorder;
      if (recorder == null) {
        final input = _linux = LinuxMicrophone(rate);
        return await input.start();
      }
      final permission = _ready ?? recorder.hasPermission(request: false);
      _ready = null;
      if (!await permission || _owner != this) {
        throw StateError('Microphone unavailable');
      }
      return await recorder.startStream(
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

  Future<void> pause() async {
    await (_linux?.pause() ?? _recorder?.pause());
  }

  Future<void> resume() async {
    await (_linux?.resume() ?? _recorder?.resume());
  }

  Future<void> stop() async {
    if (_owner != this) return;
    try {
      if (_linux case final input?) {
        await input.stop();
      } else {
        await _recorder?.stop();
      }
    } finally {
      if (_owner == this) _owner = null;
    }
  }
}
