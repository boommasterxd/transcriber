import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'desktop_microphone.dart';
import 'recording_limits.dart';
import 'wave_header.dart';

/// One bounded mono WAV take. Byte accounting happens before each write and
/// does not depend on UI updates, window visibility or progress polling.
final class DesktopWaveCapture {
  DesktopWaveCapture(this._microphone);

  final DesktopMicrophone _microphone;
  static const _rate = RecordingLimits.bytesPerSecond ~/ 2;
  static const _maxBacklog = RecordingLimits.bytesPerSecond * 3;
  late final RandomAccessFile _output;
  late final int _budget;
  StreamSubscription<Uint8List>? _audio;
  Future<void> _writes = Future.value();
  Future<void>? _closing;
  int _reserved = 0;
  int _written = 0;
  double _level = 0;
  bool _limited = false;
  bool _failed = false;
  bool _closed = false;

  Future<void> start(String path, int maxBytes) async {
    _budget = maxBytes - RecordingLimits.headerBytes;
    final file = await File(path).create(exclusive: true);
    try {
      _output = await file.open(mode: FileMode.write);
      try {
        await _output.writeFrom(waveHeader(0, _rate));
        final stream = await _microphone.start(_rate);
        _audio = stream.listen(
          _onData,
          onError: (Object _) => _fail(),
          onDone: () {
            if (_closing == null) _fail();
          },
        );
      } on Object {
        await _output.close();
        await _microphone.stop();
        rethrow;
      }
    } on Object {
      await file.delete();
      rethrow;
    }
  }

  void _onData(Uint8List bytes) {
    if (_failed || _limited || bytes.isEmpty) return;
    final length = math.min(bytes.length, _budget - _reserved);
    _reserved += length;
    if (_reserved - _written > _maxBacklog) {
      _fail();
      return;
    }
    _level = pcmLevel(bytes);
    _writes = _writes.then((_) async {
      if (_failed) return;
      try {
        await _output.writeFrom(bytes, 0, length);
        _written += length;
      } on FileSystemException {
        _fail();
      }
    });
    if (_reserved == _budget) {
      _limited = true;
      unawaited(_finish());
    }
  }

  void _fail() {
    _failed = true;
    unawaited(_finish());
  }

  Map<String, Object> progress() => {
    'bytes': _written,
    'level': _level,
    'limited': _limited,
    'stopped': _closed,
    'failed': _failed,
  };

  Future<bool> change({required bool pausing}) async {
    if (_closing != null) return false;
    await (pausing ? _microphone.pause() : _microphone.resume());
    return _closing == null;
  }

  Future<void> stop({bool discard = false}) async {
    await _finish();
    if (!discard && (_failed || _written == 0)) {
      throw const FileSystemException('Audio capture failed');
    }
  }

  Future<void> _finish() => _closing ??= _finalize();

  Future<void> _finalize() async {
    try {
      try {
        await _microphone.stop();
      } finally {
        await _audio?.cancel();
        await _writes;
      }
      // A stream can end with half a sample when the device disappears.
      if (_written.isOdd) {
        _written--;
        await _output.truncate(RecordingLimits.headerBytes + _written);
      }
      await _output.setPosition(0);
      await _output.writeFrom(waveHeader(_written, _rate));
      await _output.flush();
    } on Object {
      _failed = true;
    } finally {
      try {
        await _output.close();
      } on FileSystemException {
        _failed = true;
      }
      _closed = true;
    }
  }
}
