import 'dart:async';
import 'dart:collection';
import 'dart:typed_data' show BytesBuilder;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/catalog/dictation_evidence.dart';
import '../data/catalog/dictation_mode.dart';
import '../data/catalog/dictation_plan.dart';
import '../data/models/app_settings.dart';
import '../data/models/remote_provider.dart';
import '../data/models/speech_preferences.dart';
import '../data/repositories/dictation_lease.dart';
import '../data/repositories/settings_repository.dart';
import '../services/audio/pcm_rate_converter.dart';
import '../services/dictation/dictation_platform.dart';
import '../services/dictation/dictation_timing.dart';
import '../services/dictation/live_transcription.dart';
import '../services/dictation/live_transcription_client_factory.dart';
import '../services/dictation/pill_preview.dart';
import '../services/remote/provider_model_capabilities.dart';
import '../services/remote/remote_api_client.dart';
import '../services/remote/remote_client_factory.dart';
import '../services/transcription/text_cleanup.dart';
import '../services/transcription/transcript_formatter.dart';
import 'dictation_state.dart';

part 'dictation_connection.dart';
part 'dictation_negotiation.dart';
part 'dictation_session.dart';
part 'dictation_start.dart';

/// Coordinates one editor-bound, non-persistent dictation session.
final class DictationController extends ChangeNotifier {
  factory DictationController({
    required SettingsRepository settingsRepository,
    required DictationPlatform platform,
    bool pill = false,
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
    pill,
  );

  DictationController._(
    this._settingsRepository,
    this._platform,
    this._clientFactory,
    this._reconnectDelays,
    this._pill,
  );

  // Android accessibility editors must never receive provisional writes.
  final bool _pill;
  RemoteCancellation? _finalEdit;

  final SettingsRepository _settingsRepository;
  final DictationPlatform _platform;
  final LiveTranscriptionClientFactory _clientFactory;
  final List<Duration> _reconnectDelays;
  final Queue<Uint8List> _pendingAudio = Queue();
  int _pendingSourceBytes = 0;
  final _waveformLevel = ValueNotifier(_idleLevel);
  Duration _nextWaveform = Duration.zero;
  double _peakLevel = 0;
  DictationState _state = DictationState.initial();
  StreamSubscription<DictationPlatformEvent>? _platformSubscription;
  StreamSubscription<LiveTranscriptionEvent>? _clientSubscription;
  LiveTranscriptionClient? _client;
  LiveTranscriptionConfig? _config;
  RemoteProviderClient? _catalogClient;
  int _idleRevision = 0;
  int? _bootstrapRate;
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
  _EditorEdit? _pendingEdit;
  String _finalized = '';
  String _partial = '';
  int _connectionGeneration = 0;
  int _sessionGeneration = 0;
  int _textGeneration = 0;
  int _reconnectAttempt = 0;
  int _remainingPcmBytes = 0;
  bool _writerRunning = false;
  _StartBuffer? _startingAudio;
  PcmRateConverter? _converter;
  int _captureRate = 16000;
  bool _connected = false;
  bool _capturePaused = false;
  bool _stoppingAtLimit = false;
  bool _disposed = false;

  DictationState get state => _state;
  ValueListenable<double> get waveformLevel => _waveformLevel;
  bool get canStart => _startEditor != null;

  KeyboardEditorState? get _startEditor {
    final editor = _editor;
    if (editor == null || _state.isActive || _sessionCleanup != null) {
      return null;
    }
    return _isCurrent(editor.sessionId) ? editor : null;
  }

  Future<void> initialize({AppSettings? initialSettings}) async {
    _bootstrapRate = _knownRate(initialSettings);
    try {
      await attachEditor();
      await _displayIdle(
        initialSettings ?? await _settingsRepository.load(),
        ++_idleRevision,
      );
    } finally {
      _bootstrapRate = null;
    }
  }

  /// A direct desktop take has no idle model picker. Its start reads the
  /// current settings and credentials once the target has been validated.
  Future<void> attachEditor() async {
    _platformSubscription ??= _platform.events.listen(_handlePlatformEvent);
    final editor = await _platform.editorState();
    await _applyEditor(_reportedEditor ?? editor);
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

  Future<void> start({RemoteProviderId? captureProvider}) async {
    final editor = _startEditor;
    if (editor == null) return;
    if (!editor.microphoneGranted) {
      _fail('microphone_denied');
      return;
    }
    final sessionId = editor.sessionId;
    final generation = ++_sessionGeneration;
    _nextWaveform = Duration.zero;
    _peakLevel = 0;
    _waveformLevel.value = _idleLevel;
    _setState(
      _state.copyWith(
        phase: DictationPhase.connecting,
        progress: const DictationProgress(),
        clearError: true,
      ),
    );
    try {
      final rate = _localCaptureRate(captureProvider);
      if (rate != null) {
        await _bufferTake(sessionId, generation, rate);
        return;
      }
      final requested = await _readConfiguration(sessionId, generation);
      if (requested == null || !_ownsSession(sessionId, generation)) return;
      await _openTake(requested, sessionId, generation);
    } on LiveConnectionException catch (error) {
      await _handleStartFailure(sessionId, generation, error.code);
    } on PlatformException catch (error) {
      await _handleStartFailure(sessionId, generation, error.code);
    } catch (_) {
      await _handleStartFailure(sessionId, generation, 'connection_failed');
    }
  }

  Future<void> stop() => _stop();

  Future<void> _stop({bool atLimit = false}) =>
      DictationTiming.stop.measure(() => _completeTake(atLimit));

  Future<void> _completeTake(bool atLimit) async {
    final sessionId = _editor?.sessionId;
    final generation = _sessionGeneration;
    if (sessionId == null || !_canChangePause(sessionId, generation)) return;
    if (_state.phase == DictationPhase.connecting && _startingAudio == null) {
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
      await _finishCapture(sessionId, generation);
      if (!_ownsSession(sessionId, generation)) return;
      await _editorWrites;
      if (!_ownsSession(sessionId, generation)) return;
      await _commitRemaining(sessionId, generation);
      if (!_ownsSession(sessionId, generation)) return;
      await _endSession();
      if (generation + 1 == _sessionGeneration) _setReadyState();
    } catch (error) {
      if (_ownsSession(sessionId, generation)) {
        await _abortWithError(switch (error) {
          LiveConnectionException(:final code) => code,
          TimeoutException() => 'connection_timeout',
          _ => 'finalization_failed',
        });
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
    final cleanup = _endSession(reason: _SessionEnd.discarded);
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
    // Keep at most 1.2 seconds of unsent mono PCM16 across native packet
    // sizes. The item cap also bounds overhead from tiny partial reads.
    if (!_connected &&
        _startingAudio == null &&
        (_pendingAudio.length >= maximumPendingChunks ||
            _pendingSourceBytes + pcm.length > _captureRate * 12 ~/ 5)) {
      unawaited(_pauseForGap(sessionId, generation));
      return;
    }
    if (pcm.length > _remainingPcmBytes) {
      _finishAtLimit(sessionId, generation);
      return;
    }
    _sampleLevel(level);
    if (_capturePaused || !_canChangePause(sessionId, generation)) return;
    // Audio queued during reconnect has already been charged when it is sent.
    _remainingPcmBytes -= pcm.length;
    _lastPcmAt = _captureElapsed.elapsed;
    if (_startingAudio case final buffer?) {
      if (!buffer.add(pcm, _captureRate)) {
        unawaited(_abortWithError('connection_timeout'));
      }
    } else if (_connected) {
      _client?.addAudio(_converter?.convert(pcm) ?? pcm);
    } else {
      _pendingSourceBytes += pcm.length;
      _pendingAudio.addLast(
        Uint8List.fromList(_converter?.convert(pcm) ?? pcm),
      );
    }
    if (_remainingPcmBytes == 0) _finishAtLimit(sessionId, generation);
  }

  // Keep the first sample responsive and retain peaks between visual updates.
  // Sending the original PCM never depends on the display refresh rate.
  void _sampleLevel(double level) {
    if (level > _peakLevel) _peakLevel = level;
    final now = _captureElapsed.elapsed;
    if (now < _nextWaveform) return;
    _nextWaveform = now + const Duration(milliseconds: 32);
    _waveformLevel.value = _peakLevel;
    _peakLevel = 0;
  }

  Future<void> _applyEditor(KeyboardEditorState editor) async {
    if (_disposed) return;
    final changed = _editor?.sessionId != editor.sessionId;
    final available = editor.visible && editor.supported;
    if (_state.isActive && (changed || !available)) {
      await _endSession(reason: _SessionEnd.discarded);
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
    unawaited(_displayIdle(settings, ++_idleRevision));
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
    _state = _pill && !next.isActive && next.preview.isNotEmpty
        ? next.copyWith(progress: const DictationProgress())
        : next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_endSession(reason: _SessionEnd.discarded));
    final platformSubscription = _platformSubscription;
    _platformSubscription = null;
    unawaited(platformSubscription?.cancel());
    _waveformLevel.dispose();
    super.dispose();
  }

  static const _idleLevel = .05;
  static const int maximumPendingChunks = 120;

  String get _sessionTranscript => _joinTranscript(_finalized, _partial);
}

String _joinTranscript(String finalized, String current) {
  if (finalized.isEmpty) return current;
  if (current.isEmpty) return finalized;
  return _needsSeparator(finalized, current)
      ? '$finalized $current'
      : '$finalized$current';
}

bool _fitsSessionTranscript(String finalized, String current) =>
    _joinedTranscriptLength(finalized, current) <=
    LiveTranscriptionLimits.maximumTranscriptCharacters;

int _joinedTranscriptLength(String finalized, String current) {
  if (finalized.isEmpty || current.isEmpty) {
    return finalized.length + current.length;
  }
  return finalized.length +
      current.length +
      (_needsSeparator(finalized, current) ? 1 : 0);
}

final _whitespace = RegExp(r'\s');
final _attachedPrefix = RegExp(r'[\s.,!?;:)}\]]');

// Both inputs are nonempty. Only the two adjacent characters affect spacing.
bool _needsSeparator(String left, String right) =>
    !left.startsWith(_whitespace, left.length - 1) &&
    !right.startsWith(_attachedPrefix);
