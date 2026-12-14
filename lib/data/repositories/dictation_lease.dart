import 'dart:async';
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

/// Atomic across Flutter engines in the same process. Ports carry only a
/// release notification, never credentials, audio or an editor identifier.
final class DictationLease {
  DictationLease._(this._name, this._port) {
    _port.listen((message) {
      if (message is SendPort) _waiters.add(message);
    });
  }

  final String _name;
  final ReceivePort _port;
  final _waiters = <SendPort>{};

  static DictationLease? acquire(String name) {
    final port = ReceivePort();
    if (IsolateNameServer.registerPortWithName(port.sendPort, name)) {
      return DictationLease._(name, port);
    }
    port.close();
    return null;
  }

  static Future<void> serialize(
    String name,
    Future<void> Function() work,
  ) async {
    final timer = Stopwatch()..start();
    while (timer.elapsed < const Duration(seconds: 3)) {
      final owner = acquire(name);
      if (owner != null) {
        try {
          return await work();
        } finally {
          owner.release();
        }
      }
      final signal = ReceivePort();
      try {
        IsolateNameServer.lookupPortByName(name)?.send(signal.sendPort);
        await signal.first.timeout(
          const Duration(milliseconds: 100),
          onTimeout: () => null,
        );
      } finally {
        signal.close();
      }
    }
    throw TimeoutException('Dictation cache busy');
  }

  void release() {
    if (IsolateNameServer.lookupPortByName(_name) == _port.sendPort) {
      IsolateNameServer.removePortNameMapping(_name);
    }
    _port.close();
    for (final waiter in _waiters) {
      waiter.send(null);
    }
    _waiters.clear();
  }
}
