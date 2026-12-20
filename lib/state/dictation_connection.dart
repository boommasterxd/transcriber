part of 'dictation_controller.dart';

extension _DictationConnection on DictationController {
  Future<void> _connect(String sessionId) async {
    final config = _config!;
    final generation = ++_connectionGeneration;
    final client = _clientFactory(config);
    _client = client;
    // A replacement spans this connection only. A reconnect starts a new
    // provider document, so keep earlier confirmed text as a local prefix.
    final prefix = config.smartTranscript ? _finalized : null;
    _clientSubscription = client.events.listen(
      (event) => _handleClientEvent(event, sessionId, generation, prefix),
    );
    await client.connect();
    if (generation != _connectionGeneration || !_isCurrent(sessionId)) return;
    _connected = true;
    _reconnectAttempt = 0;
    _pendingSourceBytes = 0;
    while (_pendingAudio.isNotEmpty) {
      client.addAudio(_pendingAudio.removeFirst());
    }
  }

  void _handleClientEvent(
    LiveTranscriptionEvent event,
    String sessionId,
    int generation,
    String? prefix,
  ) {
    if (generation != _connectionGeneration ||
        !_ownsSession(sessionId, _sessionGeneration)) {
      return;
    }
    switch (event) {
      case LiveTranscriptionReady():
        break;
      case LiveTranscriptionPartial(:final text):
        if (_appendConfirmed || _state.phase == DictationPhase.connecting) {
          return;
        }
        if (!_fitsSessionTranscript(_finalized, text)) {
          unawaited(_abortWithError('provider_rejected'));
          return;
        }
        _partial = text;
        _setState(
          _state.copyWith(
            phase: _streamingPhase(true),
            progress: _state.progress.copyWith(preview: text),
          ),
        );
        if (generation == _connectionGeneration) {
          _queueEdit(sessionId, _sessionTranscript);
        }
      case LiveTranscriptionFinal(:final text):
        if (_state.phase == DictationPhase.connecting) return;
        final previous = prefix ?? _finalized;
        if (!_fitsSessionTranscript(previous, text)) {
          unawaited(_abortWithError('provider_rejected'));
          return;
        }
        _finalized = _joinTranscript(previous, text);
        _partial = '';
        _setState(
          _state.copyWith(
            phase: _streamingPhase(false),
            progress: _state.progress.copyWith(preview: text),
          ),
        );
        if (generation == _connectionGeneration &&
            _config?.mode.streamsAudio == true) {
          _queueEdit(sessionId, _finalized);
        }
      case LiveTranscriptionDisconnected():
        if (_state.phase == DictationPhase.connecting) {
          unawaited(_abortWithError('connection_failed'));
        } else {
          unawaited(_reconnect(sessionId, generation));
        }
      case LiveTranscriptionFailure(:final code):
        unawaited(_abortWithError(code));
    }
  }

  void _queueEdit(String sessionId, String text) {
    // Stop commits the latest snapshot once both the provider and recorder
    // have finished. Don't send another preview or append to a revoked field.
    // An empty SMART correction must still clear our composing range.
    if (_state.phase == DictationPhase.stopping && text.isNotEmpty) {
      _pendingEdit = null;
      return;
    }
    _pendingEdit = (
      sessionId: sessionId,
      text: text,
      generation: _textGeneration,
    );
    if (_writerRunning) return;
    _writerRunning = true;
    _editorWrites = _drainEditorQueue();
  }

  Future<void> _drainEditorQueue() async {
    try {
      while (_pendingEdit != null) {
        final pending = _pendingEdit!;
        _pendingEdit = null;
        if (pending.generation != _textGeneration ||
            !_isCurrent(pending.sessionId)) {
          continue;
        }
        await _writeEdit(pending);
      }
    } finally {
      _writerRunning = false;
    }
  }

  Future<void> _writeEdit(
    ({String sessionId, String text, int generation}) pending,
  ) async {
    try {
      if (pending.text.isEmpty) {
        // Clear only our confirmed composing range, never the host selection.
        await _platform.clearComposingText(pending.sessionId);
        return;
      }
      final written = _insertsLive
          ? await _insertConfirmed(pending.sessionId, pending.text)
          : await _platform.setComposingText(pending.sessionId, pending.text);
      if (!written) _cancelEditIfCurrent(pending.generation);
    } catch (_) {
      _cancelEditIfCurrent(pending.generation);
    }
  }

  // The queue coalesces cumulative snapshots. Reserve only the new suffix
  // before awaiting Android, which cannot acknowledge delivery to the host.
  Future<bool> _insertConfirmed(String sessionId, String text) {
    final continuation = _insertedLength > 0;
    final suffix = text.substring(_insertedLength);
    if (suffix.isEmpty) return Future.value(true);
    // Offsets always count provider characters, never generated markers.
    _insertedLength = text.length;
    return _commitOutput(sessionId, suffix, continuation: continuation);
  }

  void _cancelEditIfCurrent(int generation) {
    if (generation != _textGeneration) return;
    unawaited(_appendConfirmed ? cancel() : _abortWithError('editor_rejected'));
  }

  Future<void> _reconnect(String sessionId, int generation) async {
    final sessionGeneration = _sessionGeneration;
    if (generation != _connectionGeneration ||
        !_ownsSession(sessionId, sessionGeneration) ||
        _state.phase == DictationPhase.stopping) {
      return;
    }
    if (_reconnectAttempt >= _reconnectDelays.length) {
      await _abortWithError('reconnect_failed');
      return;
    }
    final delay = _reconnectDelays[_reconnectAttempt++];
    // Audio acknowledged by the old socket must never be replayed. Keep its
    // last visible draft locally instead of losing it to the next partial.
    if (_partial.isNotEmpty && !_appendConfirmed) {
      _finalized = _sessionTranscript;
      _partial = '';
    }
    final cleanup = _disconnectClient();
    final disconnectedGeneration = _connectionGeneration;
    _setState(_state.copyWith(phase: DictationPhase.reconnecting));
    await cleanup;
    if (!_canReconnect(sessionId, sessionGeneration, disconnectedGeneration)) {
      return;
    }
    await _waitToReconnect(delay);
    if (!_canReconnect(sessionId, sessionGeneration, disconnectedGeneration)) {
      return;
    }
    final connecting = _connect(sessionId);
    final attemptGeneration = _connectionGeneration;
    try {
      await connecting;
      if (!_canReconnect(sessionId, sessionGeneration, attemptGeneration)) {
        return;
      }
      _setState(
        _state.copyWith(
          phase: _capturePaused
              ? DictationPhase.paused
              : DictationPhase.recording,
        ),
      );
    } catch (_) {
      if (_canReconnect(sessionId, sessionGeneration, attemptGeneration)) {
        await _reconnect(sessionId, attemptGeneration);
      }
    }
  }

  Future<void> _waitToReconnect(Duration delay) {
    final waiting = Completer<void>();
    _reconnectDelay = waiting;
    _reconnectTimer = Timer(delay, _releaseReconnectDelay);
    return waiting.future;
  }

  void _releaseReconnectDelay() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _reconnectDelay?.complete();
    _reconnectDelay = null;
  }

  bool _canReconnect(String sessionId, int sessionGeneration, int generation) =>
      generation == _connectionGeneration &&
      _ownsSession(sessionId, sessionGeneration) &&
      _state.phase == DictationPhase.reconnecting;

  DictationPhase _streamingPhase(bool hasPartial) => switch (_state.phase) {
    DictationPhase.connecting ||
    DictationPhase.reconnecting ||
    DictationPhase.paused ||
    DictationPhase.stopping => _state.phase,
    _ => hasPartial ? DictationPhase.correcting : DictationPhase.recording,
  };

  // A terminal result can release its transport off the input path. Detach
  // events synchronously so a slow close cannot affect the next take.
  // Leave room for a second short take. A third waits for the first free
  // slot rather than waiting on its own (usually slowest) close handshake.
  static final _retiring = <Future<void>>{};

  Future<void> _retireClient() async {
    final closing = _disconnectClient();
    _clientCleanup = Future.value();
    _retiring.add(closing);
    unawaited(closing.then<void>((_) => _retiring.remove(closing)));
    if (_retiring.length > 2) await Future.any(_retiring);
  }

  Future<void> _disconnectClient() {
    _connected = false;
    _connectionGeneration++;
    final subscription = _clientSubscription;
    final client = _client;
    _clientSubscription = null;
    _client = null;
    if (client != null) {
      _clientCleanup = Future.wait<void>([
        if (subscription != null) subscription.cancel(),
        client.close(),
      ]).then<void>((_) {}, onError: (Object _, StackTrace _) {});
    }
    return _clientCleanup;
  }
}
