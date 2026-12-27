part of 'dictation_controller.dart';

typedef _EditorEdit = ({
  String sessionId,
  String text,
  int generation,
  int draftLength,
});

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
      case LiveTranscriptionPartial():
        _presentDraft(sessionId, generation, event);
      case LiveTranscriptionFinal(:final text):
        if (_state.phase == DictationPhase.connecting) return;
        final previous = prefix ?? _finalized;
        if (!_fitsSessionTranscript(previous, text)) {
          unawaited(_abortWithError('provider_rejected'));
          return;
        }
        _finalized = _joinTranscript(previous, text);
        _partial = '';
        if (text.trim().isNotEmpty) _recoveringDraft = false;
        _presentTranscript(sessionId, generation, text, partial: false);
      case LiveTranscriptionDisconnected():
        _handleDisconnect(sessionId, generation);
      case LiveTranscriptionFailure(:final code):
        if (code == 'connection_failed' || code == 'connection_timeout') {
          if (_recoverAtLimit()) return;
          if (_manuallyPaused) {
            unawaited(_detachStream());
            return;
          }
        }
        unawaited(_abortWithError(code));
    }
  }

  void _handleDisconnect(String sessionId, int generation) {
    if (_recoverAtLimit() || _state.phase == DictationPhase.stopping) return;
    if (_manuallyPaused) {
      unawaited(_detachStream());
    } else if (_state.phase == DictationPhase.connecting) {
      unawaited(_abortWithError('connection_failed'));
    } else {
      unawaited(_reconnect(sessionId, generation));
    }
  }

  bool get _previewOnly => _pill || _platform is PreviewOnlyPlatform;

  void _presentDraft(
    String sessionId,
    int generation,
    LiveTranscriptionPartial event,
  ) {
    if (_state.phase == DictationPhase.connecting) return;
    if (!_previewOnly && event.following.isNotEmpty && event.text == _partial) {
      return;
    }
    if (!_fitsSessionTranscript(_finalized, event.text)) {
      unawaited(_abortWithError('provider_rejected'));
      return;
    }
    _partial = event.text;
    _presentTranscript(
      sessionId,
      generation,
      event.text,
      partial: true,
      following: _previewOnly ? event.following : '',
    );
  }

  // Preserve one extra code unit so pillPreview can discard a cut grapheme.
  String _previewTail(String prefix, String draft) {
    const window = pillPreviewLimit + 1;
    if (draft.length >= window) {
      return draft.substring(draft.length - window);
    }
    final start = prefix.length + draft.length - window;
    return _joinTranscript(start > 0 ? prefix.substring(start) : prefix, draft);
  }

  void _presentTranscript(
    String sessionId,
    int generation,
    String segment, {
    required bool partial,
    String following = '',
  }) {
    final previewOnly = _previewOnly;
    final draft = following.isEmpty
        ? _partial
        : _previewTail(_partial, following);
    final text = previewOnly
        ? _previewTail(_finalized, draft)
        : _sessionTranscript;
    final draftLength = draft.length.clamp(0, text.length);
    _setState(
      _state.copyWith(
        phase: _streamingPhase(partial),
        progress: _state.progress.copyWith(
          preview: _pill
              ? pillPreview(text, draftLength)
              : previewOnly
              ? ''
              : segment,
        ),
      ),
    );
    if (_pill ||
        generation != _connectionGeneration ||
        _config?.mode.streamsAudio != true) {
      return;
    }
    // Local previews can follow late revisions without touching the editor.
    // An empty SMART correction must still clear our composing range.
    if (!previewOnly &&
        _state.phase == DictationPhase.stopping &&
        text.isNotEmpty) {
      _pendingEdit = null;
      return;
    }
    _pendingEdit = (
      sessionId: sessionId,
      text: text,
      generation: _textGeneration,
      draftLength: draftLength,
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

  Future<void> _writeEdit(_EditorEdit pending) async {
    try {
      if (pending.text.isEmpty) {
        // Clear only our confirmed composing range, never the host selection.
        await _platform.clearComposingText(pending.sessionId);
        return;
      }
      final written = await _platform.setComposingText(
        pending.sessionId,
        pending.text,
        draftLength: pending.draftLength,
      );
      if (!written) _cancelEditIfCurrent(pending.generation);
    } catch (_) {
      _cancelEditIfCurrent(pending.generation);
    }
  }

  void _cancelEditIfCurrent(int generation) {
    if (generation != _textGeneration) return;
    unawaited(_abortWithError('editor_rejected'));
  }

  bool get _manuallyPaused =>
      _state.isPaused &&
      _pauseDeadline == null &&
      _config?.mode.streamsAudio == true;

  // During startup the microphone may already be available while the
  // original connection is still negotiating and owns the buffered audio.
  bool get _needsResumeConnection => !_connected && _startingAudio == null;

  Future<bool> _readyToResume(String sessionId, int generation) async {
    // Keep the microphone paused until the replacement stream is ready.
    await _reconnect(sessionId, _connectionGeneration);
    return _canChangePause(sessionId, generation) &&
        _state.isPaused &&
        _connected;
  }

  void _recoverResumeDisconnect(String sessionId) {
    // The old socket can close while native resume is being acknowledged.
    if (_needsResumeConnection && _state.isPaused) {
      unawaited(_reconnect(sessionId, _connectionGeneration));
    }
  }

  Future<void> _detachStream() {
    // Never replay acknowledged audio. Preserve the last visible draft
    // as a local prefix before a new stream can replace it.
    if (_partial.isNotEmpty) {
      // Stopping while paused can skip reconnection entirely. Only a
      // subsequent final result can complete the resumed take.
      _recoveringDraft = true;
      _finalized = _sessionTranscript;
      _partial = '';
    }
    return _disconnectClient();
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
    final cleanup = _detachStream();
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
