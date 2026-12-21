import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kDebugMode;

import 'live_failure_classifier.dart';
import 'live_socket_sender.dart';
import 'live_socket_transport.dart';
import 'live_transcription.dart';
import 'setup_rejection.dart';

export 'live_socket_sender.dart' show LiveAudioEnvelope;

abstract interface class LiveSocket {
  Stream<Object?> get messages;
  int? get closeCode;
  String? get closeReason;
  Future<void> send(String message);
  Future<void> close();
}

typedef LiveSocketConnector = Future<LiveSocket> Function(
  Uri uri,
  Map<String, String> headers,
  void Function(void Function() abort) onCancellation,
);

final _debugConnectorKey = Object();

/// Keeps a fixture connector local to the debug app's startup zone.
T runWithDebugLiveSocket<T>(T Function() run, LiveSocketConnector connector) {
  if (!kDebugMode) throw StateError('A fixture requires a debug build.');
  return runZoned(run, zoneValues: {_debugConnectorKey: connector});
}

Future<LiveSocket> connectLiveSocket(
  Uri uri,
  Map<String, String> headers, [
  void Function(void Function() abort)? onCancellation,
]) {
  if (kDebugMode) {
    final connector = Zone.current[_debugConnectorKey] as LiveSocketConnector?;
    if (connector != null) {
      return connector(uri, headers, onCancellation ?? (_) {});
    }
  }
  return _openLiveSocket(uri, Map.of(headers), onCancellation);
}

Future<LiveSocket> _openLiveSocket(
  Uri endpoint,
  Map<String, String> requestHeaders,
  void Function(void Function() abort)? onCancellation,
) async {
  // Dart's Uri supplies port zero for ws/wss URLs without an explicit port.
  // Resolve it before the upgrade so the custom dialer and origin check agree.
  final uri = endpoint.port == 0
      ? endpoint.replace(
          port: endpoint.isScheme('wss')
              ? HttpClient.defaultHttpsPort
              : HttpClient.defaultHttpPort,
        )
      : endpoint;
  final transport = LiveSocketTransport.begin(uri);
  try {
    onCancellation?.call(() {
      requestHeaders.clear();
      transport.abort();
    });
    final socket = await WebSocket.connect(
      uri.toString(),
      headers: requestHeaders,
      customClient: transport.httpClient,
      compression: CompressionOptions.compressionOff,
      maxPayloadLength: LiveTranscriptionLimits.maximumFrameBytes,
    );
    final liveSocket = IoLiveSocket(
      socket,
      transport.abort,
      transport.messageReceived,
    );
    if (transport.aborted) {
      await liveSocket.close();
      throw const _LiveConnectionCancelled();
    }
    return liveSocket;
  } catch (_) {
    transport.abort();
    rethrow;
  } finally {
    requestHeaders.clear();
    transport.endHandshake();
  }
}

final class IoLiveSocket implements LiveSocket {
  IoLiveSocket(this._socket, this._abort, this._messageReceived);
  final WebSocket _socket;
  final void Function() _abort;
  final void Function() _messageReceived;
  bool _sending = false;
  bool _closed = false;

  @override
  Stream<Object?> get messages => _socket.map((message) {
    _messageReceived();
    return message;
  });

  @override
  int? get closeCode => _socket.closeCode;

  @override
  String? get closeReason => _socket.closeReason;

  @override
  Future<void> send(String message) async {
    if (_closed || _sending) throw StateError('Socket is not writable.');
    _sending = true;
    try {
      await _socket.addStream(Stream.value(message));
    } finally {
      _sending = false;
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      // Initiate WebSocket lifecycle cleanup even if its sink is still bound.
      await _socket
          .close(WebSocketStatus.normalClosure)
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      // A bound addStream or stalled close must still destroy the transport.
    } finally {
      _abort();
    }
  }
}

/// Shared transport lifecycle for provider-specific live transcription clients.
abstract base class LiveSocketTranscriptionClient
    implements LiveTranscriptionClient, AudioBackpressure {
  LiveSocketTranscriptionClient(
    this.connector, {
    this.connectionTimeout = const Duration(seconds: 10),
    this.closeTimeout = const Duration(seconds: 2),
  });

  final LiveSocketConnector connector;
  final Duration connectionTimeout;
  final Duration closeTimeout;
  final StreamController<LiveTranscriptionEvent> eventController =
      StreamController<LiveTranscriptionEvent>.broadcast(sync: true);
  LiveSocket? activeSocket;
  LiveSocketSender? _sender;
  StreamSubscription<Object?>? _subscription;
  _LiveConnectionAttempt? _connectionAttempt;
  final _setupTime = Stopwatch();
  Future<void>? _closing;
  bool isClosed = false;
  bool get configuring => _connectionAttempt != null;
  Duration get setupTime => _setupTime.elapsed;
  bool get hasQueuedWrites => _sender?.hasQueuedWrites ?? false;
  @override
  Future<void> get writesDrained => _sender?.drained ?? Future.value();

  @override
  Stream<LiveTranscriptionEvent> get events => eventController.stream;

  Future<void> _connectSocket(
    Uri uri,
    Map<String, String> headers,
    Object setupMessage,
    _LiveConnectionAttempt attempt,
  ) async {
    final socketCloseTimeout = closeTimeout;
    final pendingSocket = connector(uri, headers, attempt.onCancellation).then((
      socket,
    ) async {
      if (!attempt.cancelled.isCompleted) return socket;
      await _runBoundedCleanup(socket.close(), socketCloseTimeout);
      throw const _LiveConnectionCancelled();
    });
    final result = await Future.any<Object>([
      pendingSocket,
      attempt.cancelled.future.then((_) => _ConnectionSignal.cancelled),
    ]);
    if (identical(result, _ConnectionSignal.cancelled)) {
      throw const _LiveConnectionCancelled();
    }
    final socket = result as LiveSocket;
    if (!_isCurrent(attempt)) {
      await _closeSocket(socket);
      throw const _LiveConnectionCancelled();
    }
    activeSocket = socket;
    _sender = LiveSocketSender(
      write: socket.send,
      onFailure: _handleSendFailure,
    );
    _listenToSocket(socket);
    _setupTime
      ..reset()
      ..start();
    _sender!.add(jsonEncode(setupMessage));
    final setupResult = await Future.any<Object>([
      attempt.setup.future.then((_) => _ConnectionSignal.setup),
      attempt.cancelled.future.then((_) => _ConnectionSignal.cancelled),
    ]);
    if (identical(setupResult, _ConnectionSignal.cancelled)) {
      throw const _LiveConnectionCancelled();
    }
  }

  void _listenToSocket(LiveSocket socket) {
    // A worker future pauses the native subscription until its result is
    // dispatched. Later frames and the close event stay in wire order.
    _subscription = socket.messages
        .asyncMap(_decodeIncomingFrame)
        .listen(
          (message) {
            if (identical(activeSocket, socket)) {
              _dispatchSocketMessage(message);
            }
          },
          onError: (_) => _handleSocketFailure(socket, null),
          onDone: () => _handleSocketFailure(socket, _closure(socket)),
        );
  }

  String? _closure(LiveSocket socket) {
    final code = socket.closeCode;
    final reason = socket.closeReason;
    final rejected = configuring ? setupRejection(code, reason) : null;
    return rejected ?? classifyLiveSocketClosure(code, reason);
  }

  void _handleSocketFailure(LiveSocket socket, String? code) {
    if (identical(activeSocket, socket)) handleTransportFailure(code);
  }

  Future<void> connectWithSetup(
    Uri uri,
    Map<String, String> headers,
    Object setupMessage,
  ) async {
    ensureOpen();
    if (_connectionAttempt != null) {
      throw StateError('A live connection attempt is already active.');
    }
    final attempt = _LiveConnectionAttempt();
    _connectionAttempt = attempt;
    try {
      await _connectSocket(
        uri,
        headers,
        setupMessage,
        attempt,
      ).timeout(connectionTimeout);
      if (!_isCurrent(attempt)) throw const _LiveConnectionCancelled();
      if (attempt.failure case final code?) throw LiveConnectionException(code);
      emit(const LiveTranscriptionReady());
    } on TimeoutException {
      attempt.cancel();
      unawaited(close());
      throw const LiveConnectionException('connection_timeout');
    } on _LiveConnectionCancelled {
      throw const LiveConnectionException('connection_cancelled');
    } finally {
      if (identical(_connectionAttempt, attempt)) {
        _connectionAttempt = null;
      }
    }
  }

  void completeSetup() {
    _setupTime.stop();
    final setup = _connectionAttempt?.setup;
    if (setup != null && !setup.isCompleted) setup.complete();
  }

  void failSetupOrEmit(String code) {
    final setup = _connectionAttempt?.setup;
    if (setup != null) {
      _connectionAttempt?.failure = code;
      if (!setup.isCompleted) {
        setup.completeError(LiveConnectionException(code));
      }
      return;
    }
    emit(LiveTranscriptionFailure(code));
  }

  void send(Object message) {
    if (!isClosed) _sender?.add(jsonEncode(message));
  }

  void sendAudio(LiveAudioEnvelope frame, Uint8List pcm) {
    if (!isClosed) _sender?.addAudio(frame, pcm);
  }

  void _handleSendFailure() {
    failSetupOrEmit('connection_failed');
    unawaited(close());
  }

  /// Gives the provider its parsed message or rejects an invalid frame.
  Map<String, dynamic>? decodeMessage(Object? message) {
    if (message is Map<String, dynamic>) return message;
    rejectMalformedResponse();
    return null;
  }

  void rejectMalformedResponse() {
    if (isClosed) return;
    final attempt = _connectionAttempt;
    if (attempt != null && !attempt.setup.isCompleted) {
      failSetupOrEmit('provider_rejected');
    } else {
      emit(const LiveTranscriptionFailure('provider_rejected'));
    }
    unawaited(close());
  }

  void emit(LiveTranscriptionEvent event) {
    if (!isClosed) eventController.add(event);
  }

  void ensureOpen() {
    if (isClosed) throw StateError('The live transcription client is closed.');
  }

  void handleTransportFailure(String? code) {
    if (_connectionAttempt != null) {
      failSetupOrEmit(code ?? 'connection_failed');
      return;
    }
    emit(
      code == null
          ? const LiveTranscriptionDisconnected()
          : LiveTranscriptionFailure(code),
    );
  }

  void handleSocketMessage(Object? message);

  void onClosing() {}

  void _dispatchSocketMessage(Map<String, dynamic>? message) {
    try {
      handleSocketMessage(message);
    } on Object {
      rejectMalformedResponse();
    }
  }

  @override
  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    isClosed = true;
    _sender?.close();
    _sender = null;
    onClosing();
    final attempt = _connectionAttempt;
    _connectionAttempt = null;
    attempt?.cancel();
    final subscription = _subscription;
    _subscription = null;
    final socket = activeSocket;
    activeSocket = null;
    await Future.wait([
      if (subscription != null)
        _runBoundedCleanup(subscription.cancel(), closeTimeout),
      if (socket != null) _closeSocket(socket),
    ]);
    await eventController.close();
  }

  bool _isCurrent(_LiveConnectionAttempt attempt) =>
      !isClosed && identical(_connectionAttempt, attempt);

  Future<void> _closeSocket(LiveSocket socket) async {
    await _runBoundedCleanup(socket.close(), closeTimeout);
  }
}

const _liveDecodeWorkerThreshold = 128 * 1024;
final _liveJsonBytesDecoder = utf8.decoder.fuse(json.decoder);

FutureOr<Map<String, dynamic>?> _decodeIncomingFrame(Object? raw) {
  final length = switch (raw) {
    String value => value.length,
    List<int> value => value.length,
    _ => null,
  };
  if (length == null || length > LiveTranscriptionLimits.maximumFrameBytes) {
    return null;
  }
  return length < _liveDecodeWorkerThreshold
      ? _parseIncomingFrame(raw)
      : _decodeLargeFrame(raw);
}

Future<Map<String, dynamic>?> _decodeLargeFrame(Object? raw) async {
  try {
    return await Isolate.run(
      () => _parseIncomingFrame(raw),
      debugName: 'live socket JSON',
    );
  } catch (_) {
    return null;
  }
}

Map<String, dynamic>? _parseIncomingFrame(Object? raw) {
  try {
    // A UTF-16 code unit contributes at most three UTF-8 bytes. Only frames
    // near the limit need an exact check, which already runs in the worker.
    const limit = LiveTranscriptionLimits.maximumFrameBytes;
    if (raw is String &&
        raw.length > limit ~/ 3 &&
        utf8.encode(raw).length > limit) {
      return null;
    }
    final decoded = switch (raw) {
      String text => jsonDecode(text),
      List<int> bytes => _liveJsonBytesDecoder.convert(bytes),
      _ => null,
    };
    return decoded is Map<String, dynamic> ? decoded : null;
  } catch (_) {
    return null;
  }
}

Future<void> _runBoundedCleanup(
  Future<void> operation,
  Duration timeout,
) async {
  try {
    await operation.timeout(timeout, onTimeout: () {});
  } catch (_) {
    // Cleanup failures must not keep the input method in a transient state.
  }
}

final class _LiveConnectionAttempt {
  String? failure;
  final Completer<void> setup = Completer<void>();
  final Completer<void> cancelled = Completer<void>();
  void Function()? _abort;

  void onCancellation(void Function() abort) {
    if (cancelled.isCompleted) {
      abort();
    } else {
      _abort = abort;
    }
  }

  void cancel() {
    if (cancelled.isCompleted) return;
    cancelled.complete();
    _abort?.call();
    _abort = null;
  }
}

final class _LiveConnectionCancelled implements Exception {
  const _LiveConnectionCancelled();
}

enum _ConnectionSignal { setup, cancelled }
