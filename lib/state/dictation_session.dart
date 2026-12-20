part of 'dictation_controller.dart';

enum _SessionEnd { committed, failed, discarded }

extension _DictationSession on DictationController {
  void _startSessionLimits(String sessionId, int generation, int sampleRate) {
    _remainingPcmBytes = LiveTranscriptionLimits.maximumPcmBytes(sampleRate);
    _sessionDeadline = Timer(
      LiveTranscriptionLimits.maximumSessionDuration,
      () => _finishAtLimit(sessionId, generation),
    );
  }

  void _startCaptureTimer(String sessionId, int generation) {
    _pauseDeadline?.cancel();
    _pauseDeadline = null;
    _captureElapsed.start();
    _lastPcmAt = _captureElapsed.elapsed;
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_canChangePause(sessionId, generation)) return;
      final elapsed = _captureElapsed.elapsed;
      if (elapsed - _lastPcmAt >= LiveTranscriptionLimits.maximumIdleDuration) {
        _finishAtLimit(sessionId, generation);
        return;
      }
      _setState(
        _state.copyWith(progress: _state.progress.copyWith(elapsed: elapsed)),
      );
    });
  }

  void _pauseCaptureTimer(String sessionId, int generation) {
    _elapsedTimer?.cancel();
    _elapsedTimer = null;
    _captureElapsed.stop();
    _pauseDeadline = Timer(LiveTranscriptionLimits.maximumIdleDuration, () {
      if (_capturePaused) _finishAtLimit(sessionId, generation);
    });
  }

  void _finishAtLimit(String sessionId, int generation) {
    if (_canChangePause(sessionId, generation)) {
      unawaited(_stop(atLimit: true));
    }
  }

  void _stopSessionTimers() {
    _elapsedTimer?.cancel();
    _elapsedTimer = null;
    _sessionDeadline?.cancel();
    _sessionDeadline = null;
    _pauseDeadline?.cancel();
    _pauseDeadline = null;
    _captureElapsed.stop();
  }

  Future<void> _commitRemaining(String sessionId, int generation) async {
    if (!_hasStagedText) return;
    final committed = _insertsLive
        ? await _insertConfirmed(sessionId, _finalized)
        : await _commitOutput(sessionId, _sessionTranscript);
    if (!committed && _ownsSession(sessionId, generation)) {
      await _abortWithError('editor_rejected');
    }
  }

  Future<bool> _commitOutput(
    String sessionId,
    String text, {
    bool continuation = false,
  }) => DictationTiming.insertion.measure(
    () => _platform.commitText(
      sessionId,
      _output(text, continuation: continuation),
    ),
  );

  String _output(String text, {bool continuation = false}) {
    final format = _config?.speech.format ?? TranscriptFormat.standard;
    final output = TranscriptFormatter(format)
        .apply(text, continuation: continuation);
    // Optional decoration must never push a valid take over the editor limit.
    return output.length <= LiveTranscriptionLimits.maximumTranscriptCharacters
        ? output
        : text;
  }

  Future<void> _finishCapture(String sessionId, int generation) async {
    // The stopping phase already rejects further PCM. An established stream
    // can signal its end while the native recorder releases the microphone.
    // A buffered upload or reconnect still requires a successful native stop.
    final streaming = _connected && _config?.mode.streamsAudio == true;
    final stopping = _stopRecording(sessionId).then((stopped) async {
      if (!stopped && _ownsSession(sessionId, generation)) await cancel();
    });
    final opening = _startingAudio;
    if (opening != null) {
      await stopping;
      await opening.ready.future;
      if (!opening.accepted) return;
      if (_ownsSession(sessionId, generation)) {
        await _finishClient(sessionId, generation);
      }
    } else if (streaming) {
      await Future.wait([
        stopping,
        _finishClient(sessionId, generation),
      ], eagerError: true);
    } else {
      await stopping;
      if (_ownsSession(sessionId, generation)) {
        await _finishClient(sessionId, generation);
      }
    }
  }

  Future<void> _finishClient(String sessionId, int generation) async {
    if (!_connected) {
      await _disconnectClient();
      if (!_ownsSession(sessionId, generation) || _pendingAudio.isEmpty) return;
      // Stop during reconnect must drain *unsent* frames once, on exactly
      // the same route. Never re-upload frames given to the old socket.
      await _connect(sessionId);
      if (!_ownsSession(sessionId, generation)) return;
    }
    try {
      await _client?.finish();
    } catch (error) {
      final interrupted =
          error is TimeoutException ||
          (error is LiveConnectionException &&
              error.code == 'connection_failed');
      if (!_stoppingAtLimit || !interrupted || !_hasStagedText) rethrow;
    }
  }

  bool get _hasStagedText => _finalized.isNotEmpty || _partial.isNotEmpty;

  Future<LiveTranscriptionConfig?> _readConfiguration(
    String sessionId,
    int generation,
  ) async {
    if (!_ownsSession(sessionId, generation)) return null;
    // Refresh both stores for this editor. An idle keyboard's seed must never
    // determine the destination of a new recording.
    final current = _settingsRepository.load();
    final (settings, stored, credential) = await (
      current,
      _settingsRepository.speechPreferences(),
      current.then(
        (settings) => _ownsSession(sessionId, generation)
            ? _settingsRepository.apiKey(settings.asrProvider)
            : null,
      ),
    ).wait;
    if (!_ownsSession(sessionId, generation)) return null;
    final key = credential?.trim();
    if (key == null || key.isEmpty) {
      throw const LiveConnectionException('api_key_missing');
    }
    var speech = stored.forProvider(settings.asrProvider);
    var editorKey = '';
    if (speech.dictation == CleanupMode.advanced) {
      final provider = speech.editor!.provider;
      editorKey = provider == settings.asrProvider
          ? key
          : (await _settingsRepository.apiKey(provider))?.trim() ?? '';
      if (!_ownsSession(sessionId, generation)) return null;
      if (editorKey.isEmpty) {
        speech = speech.copyWith(
          cleanup: speech.cleanup.copyWith(dictation: CleanupMode.off),
        );
      }
    }
    return LiveTranscriptionConfig(
      speech: speech,
      credentials: DictationCredentials(key, cleanup: editorKey),
      provider: settings.asrProvider,
      modelId: settings.asrModelId(settings.asrProvider),
      requireFinalSegments: _appendConfirmed,
      languageCode: LiveDictationModelCatalog.languageCodeFor(
        settings.asrProvider,
        settings.transcriptionLanguage,
      ),
    );
  }

  Future<void> _abortWithError(String code) async {
    // A transport interruption at the limit can still leave text to commit.
    if (_stoppingAtLimit && code == 'connection_failed' && _hasStagedText) {
      return;
    }
    final interrupted = const {
      'connection_failed',
      'connection_timeout',
      'reconnect_failed',
    }.contains(code);
    final keep =
        interrupted && !_appendConfirmed && _config?.mode.streamsAudio == true;
    final cleanup = _endSession(
      reason: _SessionEnd.failed,
      draft: keep ? _output(_sessionTranscript) : '',
    );
    _fail(code);
    await cleanup;
  }

  Future<void> _endSession({
    _SessionEnd reason = _SessionEnd.committed,
    String draft = '',
  }) {
    final ongoing = _sessionCleanup;
    if (ongoing != null) return ongoing;
    final completed = Completer<void>();
    _sessionCleanup = completed.future;
    _sessionGeneration++;
    _textGeneration++;
    _pendingEdit = null;
    _insertedLength = 0;
    _finalized = '';
    _partial = '';
    _config = null;
    _catalogClient?.close();
    _catalogClient = null;
    _startingAudio?.release();
    _startingAudio = null;
    _converter = null;
    _pendingAudio.clear();
    _pendingSourceBytes = 0;
    _remainingPcmBytes = 0;
    _capturePaused = false;
    _stoppingAtLimit = false;
    _reconnectAttempt = 0;
    _releaseReconnectDelay();
    _stopSessionTimers();
    _captureElapsed.reset();
    final sessionId = reason == _SessionEnd.committed
        ? null
        : _editor?.sessionId;
    unawaited(_cleanupSession(sessionId, completed, draft, reason));
    return completed.future;
  }

  Future<void> _cleanupSession(
    String? discardedSessionId,
    Completer<void> completed,
    String draft,
    _SessionEnd reason,
  ) async {
    try {
      await Future.wait([
        reason == _SessionEnd.discarded ? _disconnectClient() : _retireClient(),
        if (discardedSessionId != null)
          _discardRecording(discardedSessionId, draft),
      ]);
    } catch (_) {
      // Cleanup failures must not keep the keyboard in a transient state.
    } finally {
      _recordingStop = null;
      _sessionCleanup = null;
      completed.complete();
      // Rebuild the retry action only after the recorder and editor are free.
      if (canStart) _setState(_state);
    }
  }

  Future<void> _discardRecording(String sessionId, String draft) async {
    var stopped = false;
    try {
      stopped = await _stopRecording(sessionId);
    } catch (_) {
      // The platform may have already revoked the editor session.
    }
    await _editorWrites;
    if (_appendConfirmed) return;
    try {
      if (stopped && draft.isNotEmpty && _isCurrent(sessionId)) {
        if (await _platform.commitText(sessionId, draft)) return;
      }
      await _platform.clearComposingText(sessionId);
    } catch (_) {
      // Native lifecycle cleanup also clears composition for a revoked editor.
    }
  }

  // A concurrent provider failure must respect the same native stop verdict.
  Future<bool> _stopRecording(String sessionId) =>
      _recordingStop ??= _stopAfterRecordingChange(sessionId);

  Future<bool> _stopAfterRecordingChange(String sessionId) async {
    try {
      await _recordingChange;
    } catch (_) {
      // Stop also rolls back a partially completed platform transition.
    }
    return _platform.stopRecording(sessionId);
  }

  Future<void> _pauseForGap(String sessionId, int generation) async {
    // Keep the original queued audio intact and reject subsequent chunks
    // synchronously, including while Android is acknowledging the pause.
    _capturePaused = true;
    _pauseCaptureTimer(sessionId, generation);
    _setState(_state.copyWith(errorCode: 'audio_gap'));
    try {
      if (_recordingChange != null) {
        await _recordingChange;
      } else {
        await _changeRecording(() => _platform.pauseRecording(sessionId));
      }
      if (_canChangePause(sessionId, generation) && _connected) {
        _setState(_state.copyWith(phase: DictationPhase.paused));
      }
    } catch (_) {
      if (_canChangePause(sessionId, generation)) {
        await _abortWithError('audio_state_failed');
      }
    }
  }

  Future<void> _changeRecording(Future<void> Function() change) async {
    final pending = Future<void>.sync(change);
    _recordingChange = pending;
    try {
      await pending;
    } finally {
      _recordingChange = null;
    }
  }

  Future<void> _handleStartFailure(
    String sessionId,
    int generation,
    String code,
  ) async {
    if (_ownsSession(sessionId, generation)) await _abortWithError(code);
  }
}
