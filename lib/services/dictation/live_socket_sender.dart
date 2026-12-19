import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

/// Fixed JSON around a Base64 string. Only the PCM changes between frames.
final class LiveAudioEnvelope {
  LiveAudioEnvelope(this._prefix, this._suffix)
    : _bytes = utf8.encode(_prefix).length + utf8.encode(_suffix).length;

  final String _prefix;
  final String _suffix;
  final int _bytes;
}

/// Bounds queued and in-flight UTF-8 data while honoring transport backpressure.
final class LiveSocketSender {
  LiveSocketSender({
    required this.write,
    required this.onFailure,
    this.maximumPendingBytes = 256 * 1024,
    this.writeTimeout = const Duration(seconds: 5),
  });

  final Future<void> Function(String message) write;
  final void Function() onFailure;
  final int maximumPendingBytes;
  final Duration writeTimeout;
  final Queue<({String text, int bytes})> _pending = Queue();
  int _pendingBytes = 0;
  bool _writing = false;
  bool _closed = false;
  Completer<void>? _drained;

  bool get hasQueuedWrites => _pending.isNotEmpty;

  /// A stop marker shares the audio FIFO. Don't start a response grace period
  /// while the transport is still busy writing preceding audio.
  Future<void> get drained =>
      _writing ? (_drained ??= Completer<void>()).future : Future.value();

  void add(String message) {
    if (_closed) return;
    if (message.length > maximumPendingBytes) {
      _fail();
      return;
    }
    _enqueue(message, utf8.encode(message).length);
  }

  void addAudio(LiveAudioEnvelope frame, Uint8List pcm) {
    if (_closed) return;
    // Base64 is JSON-safe ASCII. Count padded bytes before allocating the
    // payload and avoid re-escaping and re-encoding it just to get its size.
    final bytes = frame._bytes + 4 * ((pcm.length + 2) ~/ 3);
    if (_pendingBytes + bytes > maximumPendingBytes) return _fail();
    _enqueue('${frame._prefix}${base64Encode(pcm)}${frame._suffix}', bytes);
  }

  void _enqueue(String message, int bytes) {
    if (_pendingBytes + bytes > maximumPendingBytes) return _fail();
    _pending.add((text: message, bytes: bytes));
    _pendingBytes += bytes;
    if (!_writing) unawaited(_drain());
  }

  Future<void> _drain() async {
    _writing = true;
    try {
      while (!_closed && _pending.isNotEmpty) {
        final message = _pending.removeFirst();
        await write(message.text).timeout(writeTimeout);
        if (!_closed) _pendingBytes -= message.bytes;
      }
    } catch (_) {
      _fail();
    } finally {
      _writing = false;
      _notifyDrained();
    }
  }

  void _notifyDrained() {
    _drained?.complete();
    _drained = null;
  }

  void _fail() {
    if (_closed) return;
    close();
    onFailure();
  }

  void close() {
    _closed = true;
    _pending.clear();
    _pendingBytes = 0;
    _notifyDrained();
  }
}
