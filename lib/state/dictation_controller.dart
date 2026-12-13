import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/models/app_settings.dart';
import '../data/models/speech_preferences.dart';
import '../data/repositories/settings_repository.dart';
import '../services/dictation/dictation_platform.dart';
import '../services/dictation/live_transcription.dart';
import '../services/dictation/live_transcription_client_factory.dart';
import 'dictation_state.dart';

part 'dictation_connection.dart';
part 'dictation_session.dart';

/// Coordinates one editor-bound, non-persistent dictation session.
final class DictationController extends ChangeNotifier {
  factory DictationController({
    required SettingsRepository settingsRepository,
    required DictationPlatform platform,
    bool appendConfirmed = false,
    LiveTranscriptionClientFactory clientFactory =
        createLiveTranscriptionClient,
    List<Duration> reconnectDelays = const [
      Duration(milliseconds: 400),
      Duration(milliseconds: 900),
      Duration(milliseconds: 1800),
    ],
  }) => DictationController._(
    settingsRepository,
    platform,
    clientFactory,
    reconnectDelays,
    appendConfirmed,
  );

  DictationController._(
    this._settingsRepository,
    this._platform,
    this._clientFactory,
    this._reconnectDelays,
    this._appendConfirmed,
  );

  // Accessibility editors cannot replace a composing range.
  final bool _appendConfirmed;
  int _insertedLength = 0;
  bool get _insertsLive =>
      _appendConfirmed && _config?.mode.streamsAudio == true;

  final SettingsRepository _settingsRepository;
  final DictationPlatform _platform;
  final LiveTranscriptionClientFactory _clientFactory;
  final List<Duration> _reconnectDelays;
  final Queue<Uint8List> _pendingAudio = Queue();
  final _waveformLevels = ValueNotifier<List<double>>(_idleWaveform);
  DictationState _state = DictationState.initial();
  StreamSubscription<DictationPlatformEvent>? _platformSubscription;
  StreamSubscription<LiveTranscriptionEvent>? _clientSubscription;
  LiveTranscriptionClient? _client;
  LiveTranscriptionConfig? _config;
  KeyboardEditorState? _editor;
  KeyboardEditorState? _reportedEditor;
  Timer? _elapsedTimer;
  Timer? _sessionDeadline;
  Timer? _pauseDeadline;
  Timer? _reconnectTimer;
  Completer<void>? _reconnectDelay;
  final Stopwatch _captureElapsed = Stopwatch();
  Duration _lastPcmAt = Duration.zero;
  Future<void> _editorWrites = Future.value();
  Future<void> _editorTransitions = Future.value();
  Future<void> _clientCleanup = Future.value();
  Future<void>? _sessionCleanup;
  Future<void>? _recordingChange;
  Future<bool>? _recordingStop;
  ({String sessionId, String text, int generation})? _pendingEdit;
  String _finalized = '';
  String _partial = '';
  int _connectionGeneration = 0;
  int _sessionGeneration = 0;
  int _textGeneration = 0;
  int _reconnectAttempt = 0;
  int _remainingPcmBytes = 0;
  bool _writerRunning = false;
  bool _connected = false;
  bool _capturePaused = false;
  bool _stoppingAtLimit = false;
  bool _disposed = false;

  DictationState get state => _state;
  ValueListenable<List<double>> get waveformLevels => _waveformLevels;

  Future<void> initialize({AppSettings? initialSettings}) async {
    if (initialSettings != null) updateIdleModel(initialSettings);
    _platformSubscription ??= _platform.events.listen(_handlePlatformEvent);
    final editor = await _platform.editorState();
    await _applyEditor(_reportedEditor ?? editor);
    if (initialSettings == null) {
      updateIdleModel(await _settingsRepository.load());
    }
  }

  /// A delayed Android shortcut cannot start dictation in a different field.
  void toggleFromShortcut(String sessionId) {
    if (_editor?.sessionId != sessionId || !_isCurrent(sessionId)) return;
    if (_state.phase == DictationPhase.ready) {
      unawaited(start());
    } else if (_state.isActive && _state.phase != DictationPhase.stopping) {
      unawaited(stop());
    }
  }

  Future<void> start() async {
    final editor = _editor;
    if (_state.isActive ||
        _sessionCleanup != null ||
        editor == null ||
        !_isCurrent(editor.sessionId)) {
      return;
    }
    if (!editor.microphoneGranted) {
      _fail('microphone_denied');
      return;
    }
    final sessionId = editor.sessionId;
    final generation = ++_sessionGeneration;
    _waveformLevels.value = _idleWaveform;
    _setState(
      _state.copyWith(
        phase: DictationPhase.connecting,
        progress: const DictationProgress(),
        clearError: true,
      ),
    );
    try {
      final config = await _readConfiguration(sessionId, generation);
      if (config == null || !_ownsSession(sessionId, generation)) return;
      _config = config;
      _setState(
        _state.copyWith(
          selection: DictationModelSelection(
            provider: config.provider,
            modelId: config.modelId,
          ),
        ),
      );
      if (!_ownsSession(sessionId, generation)) return;
      _startSessionLimits(sessionId, generation, config.sampleRate);
      await _connect(sessionId);
      if (!_ownsSession(sessionId, generation)) return;
      await _changeRecording(
        () => _platform.startRecording(sessionId, config.sampleRate),
      );
      if (!_ownsSession(sessionId, generation)) return;
      _startCaptureTimer(sessionId, generation);
      _setState(_state.copyWith(phase: DictationPhase.recording));
    } on LiveConnectionException catch (error) {
      await _handleStartFailure(sessionId, generation, error.code);
    } on PlatformException catch (error) {
      await _handleStartFailure(sessionId, generation, error.code);
    } catch (_) {
      await _handleStartFailure(sessionId, generation, 'connection_failed');
    }
  }

  Future<void> stop() => _stop();

  Future<void> _stop({bool atLimit = false}) async {
    final sessionId = _editor?.sessionId;
    final generation = _sessionGeneration;
    if (sessionId == null || !_canChangePause(sessionId, generation)) return;
    if (_state.phase == DictationPhase.connecting) {
      await cancel();
      return;
    }
    _stoppingAtLimit = atLimit;
    _stopSessionTimers();
    _setState(
      _state.copyWith(
        phase: DictationPhase.stopping,
        progress: _state.progress.copyWith(elapsed: _captureElapsed.elapsed),
      ),
    );
    _releaseReconnectDelay();
    try {
      if (!_ownsSession(sessionId, generation)) return;
      final stopped = await _stopRecording(sessionId);
      if (!_ownsSession(sessionId, generation)) return;
      if (!stopped) {
        await cancel();
        return;
      }
      await _finishClient();
      if (!_ownsSession(sessionId, generation)) return;
      await _editorWrites;
      if (!_ownsSession(sessionId, generation)) return;
      // Live pill finals, including the last turn, went through the writer.
      final transcript = _insertsLive ? '' : _sessionTranscript;
      if (transcript.isNotEmpty) {
        final committed = await _platform.commitText(sessionId, transcript);
        if (!committed && _ownsSession(sessionId, generation)) {
          await _abortWithError('finalization_failed');
          return;
        }
      }
      if (!_ownsSession(sessionId, generation)) return;
      await _endSession();
      if (generation + 1 == _sessionGeneration) _setReadyState();
    } catch (error) {
      if (_ownsSession(sessionId, generation)) {
        await _abortWithError(
          error is LiveConnectionException ? error.code : 'finalization_failed',
        );
      }
    }
  }

  Future<void> togglePause() async {
    final editor = _editor;
    final generation = _sessionGeneration;
    if (editor == null ||
        !_ownsSession(editor.sessionId, generation) ||
        _recordingChange != null) {
      return;
    }
    final sessionId = editor.sessionId;
    try {
      if (_state.phase == DictationPhase.paused) {
        await _changeRecording(() => _platform.resumeRecording(sessionId));
        if (!_canChangePause(sessionId, generation)) return;
        _capturePaused = false;
        _startCaptureTimer(sessionId, generation);
        if (_state.phase != DictationPhase.reconnecting) {
          _setState(
            _state.copyWith(phase: DictationPhase.recording, clearError: true),
          );
        }
      } else if (_state.phase == DictationPhase.recording ||
          _state.phase == DictationPhase.correcting) {
        await _changeRecording(() => _platform.pauseRecording(sessionId));
        if (!_canChangePause(sessionId, generation)) return;
        _capturePaused = true;
        _pauseCaptureTimer(sessionId, generation);
        _setState(
          _state.copyWith(
            phase: _state.phase == DictationPhase.reconnecting
                ? DictationPhase.reconnecting
                : DictationPhase.paused,
            progress: _state.progress.copyWith(
              elapsed: _captureElapsed.elapsed,
            ),
          ),
        );
      }
    } on PlatformException catch (error) {
      if (_canChangePause(sessionId, generation)) {
        await _abortWithError(error.code);
      }
    } catch (_) {
      if (_canChangePause(sessionId, generation)) {
        await _abortWithError('audio_state_failed');
      }
    }
  }

  Future<void> cancel() async {
    final cleanup = _endSession(discard: true);
    final generation = _sessionGeneration;
    await cleanup;
    if (generation == _sessionGeneration) _setReadyState();
  }

  Future<void> switchBack() async {
    await cancel();
    await _platform.switchToPreviousInputMethod();
  }

  Future<void> deleteBackward() async {
    final editor = _editor;
    if (editor == null || !_isCurrent(editor.sessionId)) return;
    await _platform.deleteBackward(editor.sessionId);
  }

  void _handlePlatformEvent(DictationPlatformEvent event) {
    switch (event) {
      case DictationEditorChanged(:final editor):
        _queueEditorTransition(editor);
      case DictationAudioChunk(:final sessionId, :final pcm, :final level):
        _handleAudio(sessionId, pcm, level);
      case DictationPlatformFailure(:final sessionId, :final code):
        if (_ownsSession(sessionId, _sessionGeneration)) {
          unawaited(_abortWithError(code));
        }
    }
  }

  void _queueEditorTransition(KeyboardEditorState editor) {
    // Stop audio and text delivery before asynchronous editor cleanup begins.
    _reportedEditor = editor;
    final transition = _editorTransitions.then((_) => _applyEditor(editor));
    _editorTransitions = transition.onError((_, _) {});
    unawaited(_editorTransitions);
  }

  void _handleAudio(String sessionId, Uint8List pcm, double level) {
    final generation = _sessionGeneration;
    if (pcm.isEmpty ||
        _capturePaused ||
        !_canChangePause(sessionId, generation)) {
      return;
    }
    if (!_connected && _pendingAudio.length >= maximumPendingChunks) {
      unawaited(_pauseForGap(sessionId, generation));
      return;
    }
    if (pcm.length > _remainingPcmBytes) {
      _finishAtLimit(sessionId, generation);
      return;
    }
    _waveformLevels.value = List.unmodifiable([
      ..._waveformLevels.value.skip(1),
      level,
    ]);
    if (_capturePaused || !_canChangePause(sessionId, generation)) return;
    // Audio queued during reconnect has already been charged when it is sent.
    _remainingPcmBytes -= pcm.length;
    _lastPcmAt = _captureElapsed.elapsed;
    if (_connected) {
      _client?.addAudio(pcm);
    } else {
      _pendingAudio.addLast(Uint8List.fromList(pcm));
    }
    if (_remainingPcmBytes == 0) _finishAtLimit(sessionId, generation);
  }

  Future<void> _applyEditor(KeyboardEditorState editor) async {
    if (_disposed) return;
    final changed = _editor?.sessionId != editor.sessionId;
    final available = editor.visible && editor.supported;
    if (_state.isActive && (changed || !available)) {
      await _endSession(discard: true);
    }
    if (_disposed) return;
    _editor = editor;
    _setState(
      _state.copyWith(
        phase: _state.isActive && !changed && available
            ? _state.phase
            : available
            ? DictationPhase.ready
            : DictationPhase.unavailable,
        editor: DictationEditorStatus(
          visible: editor.visible,
          supported: editor.supported,
          microphoneGranted: editor.microphoneGranted,
        ),
        clearError: true,
      ),
    );
  }

  void updateIdleModel(AppSettings settings) {
    if (_state.isActive) return;
    final provider = settings.asrProvider;
    final modelId = LiveDictationModelCatalog.modelFor(settings);
    if (_state.provider == provider && _state.modelId == modelId) return;
    _setState(
      _state.copyWith(
        selection: DictationModelSelection(
          provider: provider,
          modelId: modelId,
        ),
      ),
    );
  }

  void _setReadyState() {
    final editor = _editor;
    final available = editor?.visible == true && editor?.supported == true;
    _setState(
      _state.copyWith(
        phase: available ? DictationPhase.ready : DictationPhase.unavailable,
        progress: const DictationProgress(),
        clearError: true,
      ),
    );
  }

  void _fail(String code) {
    _setState(_state.copyWith(phase: DictationPhase.error, errorCode: code));
  }

  bool _isCurrent(String sessionId) =>
      !_disposed &&
      _acceptsEditor(_editor, sessionId) &&
      (_reportedEditor == null || _acceptsEditor(_reportedEditor, sessionId));

  bool _acceptsEditor(KeyboardEditorState? editor, String sessionId) =>
      editor?.sessionId == sessionId &&
      editor?.visible == true &&
      editor?.supported == true;

  bool _ownsSession(String sessionId, int generation) =>
      generation == _sessionGeneration &&
      _sessionCleanup == null &&
      _state.isActive &&
      _isCurrent(sessionId);

  bool _canChangePause(String sessionId, int generation) =>
      _ownsSession(sessionId, generation) &&
      _state.phase != DictationPhase.stopping;

  void _setState(DictationState next) {
    if (_disposed) return;
    _state = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_endSession(discard: true));
    final platformSubscription = _platformSubscription;
    _platformSubscription = null;
    unawaited(platformSubscription?.cancel());
    _waveformLevels.dispose();
    super.dispose();
  }

  static final _idleWaveform = List<double>.unmodifiable(List.filled(42, 0.12));
  static const int maximumPendingChunks = 12;

  String get _sessionTranscript => _joinTranscript(_finalized, _partial);
}

String _joinTranscript(String finalized, String current) {
  if (finalized.isEmpty) return current;
  if (current.isEmpty) return finalized;
  if (_hasBoundaryWhitespace(finalized, current) ||
      _startsWithPunctuation(current)) {
    return '$finalized$current';
  }
  return '$finalized $current';
}

bool _fitsSessionTranscript(String finalized, String current) =>
    _joinedTranscriptLength(finalized, current) <=
    LiveTranscriptionLimits.maximumTranscriptCharacters;

int _joinedTranscriptLength(String finalized, String current) {
  if (finalized.isEmpty || current.isEmpty) {
    return finalized.length + current.length;
  }
  final needsSeparator =
      !_hasBoundaryWhitespace(finalized, current) &&
      !_startsWithPunctuation(current);
  return finalized.length + current.length + (needsSeparator ? 1 : 0);
}

bool _hasBoundaryWhitespace(String left, String right) =>
    RegExp(r'\s$').hasMatch(left) || RegExp(r'^\s').hasMatch(right);

bool _startsWithPunctuation(String value) =>
    RegExp(r'^[.,!?;:)}\]]').hasMatch(value);
