import 'dart:async';
import 'dart:typed_data';

import '../desktop/desktop_host.dart';

/// Each active segment has a new native capture source. A paused capture must
/// not release buffered samples from the pause when the user resumes.
final class LinuxMicrophone {
  LinuxMicrophone(this._rate);

  final int _rate;
  final _output = StreamController<Uint8List>();
  Future<void>? _reader;
  Future<void> _operation = Future.value();
  bool _active = false;

  Future<Stream<Uint8List>> start() async {
    await resume();
    return _output.stream;
  }

  Future<void> _serialize(Future<void> Function() next) {
    final result = _operation.then((_) => next());
    // Report failure to the original caller, but keep stop available.
    _operation = result.catchError((Object _) {});
    return result;
  }

  Future<void> resume() => _serialize(() async {
    if (_output.isClosed || _active) return;
    final first = await DesktopHost.channel.invokeMethod<Uint8List>(
      'microphone',
      {'action': 'start', 'rate': _rate},
    );
    _active = true;
    if (first != null && first.isNotEmpty) _output.add(first);
    _reader = _read();
  });

  Future<void> _read() async {
    while (_active) {
      try {
        final bytes = await DesktopHost.channel.invokeMethod<Uint8List>(
          'microphone',
          {'action': 'read'},
        );
        if (bytes == null) throw StateError('Microphone unavailable');
        if (_active && bytes.isNotEmpty) _output.add(bytes);
      } on Object catch (error) {
        if (_active) _output.addError(error);
        break;
      }
    }
  }

  Future<void> pause() => _serialize(_stopSegment);

  Future<void> _stopSegment() async {
    if (!_active) return;
    _active = false;
    // Native teardown wakes the pending pull. Join both before a new segment
    // can start, so an old packet cannot enter the next recording.
    final reader = _reader;
    try {
      await DesktopHost.channel.invokeMethod<void>('microphone', {
        'action': 'stop',
      });
    } finally {
      await reader;
      _reader = null;
    }
  }

  Future<void> stop() => _serialize(() async {
    try {
      await _stopSegment();
    } finally {
      // A revoked take may never have subscribed to the stream.
      unawaited(_output.close());
    }
  });
}
