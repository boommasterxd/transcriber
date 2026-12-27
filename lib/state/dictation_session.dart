part of 'dictation_controller.dart';

enum _SessionEnd { committed, failed, discarded }

extension _DictationSession on DictationController {
  bool _ownsSession(String sessionId, int generation) =>
      generation == _sessionGeneration &&
      _sessionCleanup == null &&
      _state.isActive &&
      _isCurrent(sessionId);

  bool _canChangePause(String sessionId, int generation) =>
      _ownsSession(sessionId, generation) &&
      _state.phase != DictationPhase.stopping;

  void _queueEditorTransition(KeyboardEditorState editor) {
    if (_disposed) return;
    final previous = _reportedEditor ?? _editor;
    // Invalidate gestures and delivery before cleanup. Even a hide and return
    // to the same field can occur between two Flutter frames.
    _reportedEditor = editor;
    if (previous?.sessionId != editor.sessionId ||
        !editor.visible ||
        !editor.supported) {
      _editorChanges.value++;
    }
    final transition = _editorTransitions.then((_) => _applyEditor(editor));
    _editorTransitions = transition.onError((_, _) {});
    unawaited(_editorTransitions);
  }

  void _startSessionLimits(String sessionId, int generation, int sampleRate) {
    _remainingPcmBytes = LiveTranscriptionLimits.maximumPcmBytes(sampleRate);
    _armSessionDeadline(sessionId, generation);
  }

  void _armSessionDeadline(String sessionId, int generation) {
    _sessionDeadline = Timer(
      LiveTranscriptionLimits.maximumSessionDuration - _captureElapsed.elapsed,
      () => _finishAtLimit(sessionId, generation),
    );
  }

  void _startCaptureTimer(String sessionId, int generation) {
    if (_sessionDeadline == null) _armSessionDeadline(sessionId, generation);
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

  Future<void> _resumeCapture(String sessionId, int generation) async {
    if (_needsResumeConnection &&
        !await _readyToResume(sessionId, generation)) {
      return;
    }
    await _changeRecording(() => _platform.resumeRecording(sessionId));
    if (!_canChangePause(sessionId, generation)) return;
    _capturePaused = false;
    _startCaptureTimer(sessionId, generation);
    _recoverResumeDisconnect(sessionId);
    if (_state.phase != DictationPhase.reconnecting) {
      _setState(
        _state.copyWith(phase: DictationPhase.recording, clearError: true),
      );
    }
  }

  void _pauseCaptureTimer({required bool manual}) {
    _elapsedTimer?.cancel();
    _elapsedTimer = null;
    _captureElapsed.stop();
    if (!manual) return;
    _sessionDeadline?.cancel();
    _sessionDeadline = null;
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
    // The provider's revision window has ended. Late events must not change
    // the text or its confirmation status while editing or formatting it.
    unawaited(_disconnectClient());
    final recovery = _recoveringDraft || _partial.isNotEmpty;
    final config = _config!;
    var text = _sessionTranscript;
    if (config.smartTranscript &&
        config.speech.dictation == CleanupMode.advanced &&
        !_recoveringDraft &&
        _finalized.isNotEmpty) {
      text = await _editSnapshot(config);
      if (!_ownsSession(sessionId, generation)) return;
    }
    final output = await _output(text);
    if (!_ownsSession(sessionId, generation)) return;
    if (output.trim().isEmpty) return cancel();
    final committed = await DictationTiming.insertion.measure(
      () => _platform.commitText(sessionId, output, recovery: recovery),
    );
    if (!committed && _ownsSession(sessionId, generation)) {
      await _abortWithError(
        recovery ? 'incomplete_dictation' : 'editor_rejected',
      );
    }
  }

  // SMART replaces previous turns. Edit just the last confirmed document,
  // never overlapping versions or a still-speculative ending.
  Future<String> _editSnapshot(LiveTranscriptionConfig config) async {
    final editor = config.speech.editor;
    final key = config.credentials.cleanup;
    if (editor == null || key.isEmpty) return _sessionTranscript;
    final cancellation = _finalEdit = RemoteCancellation();
    final client = RemoteClientFactory.create(editor.provider, key);
    try {
      final cleanup = TextCleanup(config.speech, client);
      final edited = await DictationTiming.cleanup.measure(
        () => cleanup.refine(_finalized, cancellation, live: true),
      );
      if (!_fitsSessionTranscript(edited, _partial)) return _sessionTranscript;
      return _joinTranscript(edited, _partial);
    } finally {
      if (identical(_finalEdit, cancellation)) _finalEdit = null;
      client.close();
    }
  }

  Future<String> _output(String text) async {
    final format = _config?.speech.format ?? TranscriptFormat.standard;
    final output = await TranscriptFormatter(format).formatRecording(text);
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
      if (!_ownsSession(sessionId, generation)) return;
      if (_pendingAudio.isEmpty) {
        _recoverAtLimit();
        return;
      }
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
      if (!interrupted || !_ownsSession(sessionId, generation)) rethrow;
      if (!_recoverAtLimit()) rethrow;
    }
  }

  // The recorder can reach its limit while the provider is still revising
  // a draft. A transport failure must not promote it to a replacement.
  bool _recoverAtLimit() {
    if (!_finishingAtLimit || !_hasStagedText) return false;
    _recoveringDraft = true;
    return true;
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
    final selected = (current, _settingsRepository.speechPreferences()).wait
        .then((pair) {
          final (settings, stored) = pair;
          return (settings, stored.forProvider(settings.asrProvider));
        });
    // A separate editor only depends on the approved route, not on the
    // transcription credential. A shared provider still uses one key read.
    final ((settings, stored), credential, editorCredential) = await (
      selected,
      current.then(
        (settings) => _ownsSession(sessionId, generation)
            ? _settingsRepository.apiKey(settings.asrProvider)
            : null,
      ),
      selected.then<String?>((route) {
        final (settings, speech) = route;
        if (!_ownsSession(sessionId, generation) ||
            speech.dictation != CleanupMode.advanced ||
            speech.editor?.provider == settings.asrProvider) {
          return null;
        }
        return _settingsRepository.apiKey(speech.editor!.provider);
      }),
    ).wait;
    if (!_ownsSession(sessionId, generation)) return null;
    final key = credential?.trim();
    if (key == null || key.isEmpty) {
      throw const LiveConnectionException('api_key_missing');
    }
    if (stored.keepScreenOn) {
      _displaySession = sessionId;
      unawaited(_platform.keepScreenOn(sessionId, true));
    }
    var speech = stored;
    var editorKey = '';
    if (speech.dictation == CleanupMode.advanced) {
      final provider = speech.editor!.provider;
      editorKey = provider == settings.asrProvider
          ? key
          : editorCredential?.trim() ?? '';
      if (editorKey.isEmpty) {
        speech = speech.copyWith(
          cleanup: speech.cleanup.copyWith(dictation: CleanupMode.automatic),
        );
      }
    }
    return LiveTranscriptionConfig(
      speech: speech,
      credentials: DictationCredentials(key, cleanup: editorKey),
      provider: settings.asrProvider,
      modelId: settings.asrModelId(settings.asrProvider),
      pill: _pill,
      languageCode: LiveDictationModelCatalog.languageCodeFor(
        settings.asrProvider,
        settings.transcriptionLanguage,
      ),
    );
  }

  Future<void> _abortWithError(String code) async {
    final interrupted = const {
      'connection_failed',
      'connection_timeout',
      'reconnect_failed',
    }.contains(code);
    final keep = interrupted && !_pill && _config?.mode.streamsAudio == true;
    final cleanup = _endSession(
      reason: _SessionEnd.failed,
      draft: keep ? _recoveryDraft(_sessionTranscript) : null,
    );
    _fail(code);
    await cleanup;
  }

  Future<String> _recoveryDraft(String text) async {
    try {
      return await _output(text);
    } catch (_) {
      // Formatting is optional. Preserve the draft if the worker fails.
      return text;
    }
  }

  Future<void> _endSession({
    _SessionEnd reason = _SessionEnd.committed,
    Future<String>? draft,
  }) {
    final ongoing = _sessionCleanup;
    if (ongoing != null) return ongoing;
    if (_displaySession case final id?) {
      _displaySession = null;
      unawaited(_platform.keepScreenOn(id, false));
    }
    final completed = Completer<void>();
    _sessionCleanup = completed.future;
    _sessionGeneration++;
    _textGeneration++;
    _pendingEdit = null;
    _finalEdit?.cancel();
    _finalEdit = null;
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
    _finishingAtLimit = false;
    _recoveringDraft = false;
    _reconnectAttempt = 0;
    _releaseReconnectDelay();
    _stopSessionTimers();
    _captureElapsed.reset();
    final sessionId = reason == _SessionEnd.committed
        ? null
        : _editor?.sessionId;
    // Drop any held pill draft as soon as the take is invalidated.
    if (_pill && reason == _SessionEnd.discarded && _state.isLive) {
      _setState(_state);
    }
    unawaited(_cleanupSession(sessionId, completed, draft, reason));
    return completed.future;
  }

  Future<void> _cleanupSession(
    String? discardedSessionId,
    Completer<void> completed,
    Future<String>? draft,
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

  Future<void> _discardRecording(
    String sessionId,
    Future<String>? recovery,
  ) async {
    var stopped = false;
    try {
      stopped = await _stopRecording(sessionId);
    } catch (_) {
      // The platform may have already revoked the editor session.
    }
    await _editorWrites;
    if (_pill) return;
    try {
      final draft = await recovery ?? '';
      if (stopped && draft.trim().isNotEmpty && _isCurrent(sessionId)) {
        if (await _platform.commitText(sessionId, draft, recovery: true)) {
          return;
        }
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
    _pauseCaptureTimer(manual: false);
    _pauseDeadline = Timer(LiveTranscriptionLimits.maximumIdleDuration, () {
      if (_capturePaused) _finishAtLimit(sessionId, generation);
    });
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
