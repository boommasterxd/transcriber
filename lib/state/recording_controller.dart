import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:record/record.dart';

import '../services/storage/managed_audio_file.dart';
import '../services/audio/audio_recorder_service.dart';
import '../services/audio/recording_limits.dart';
import '../data/models/app_settings.dart';
import '../data/models/speech_preferences.dart';
import '../services/audio/live_recording.dart';
import 'providers.dart';
import 'settings_controller.dart';

class RecordingBoundary {
  const RecordingBoundary({
    this.maxDurationSec = 0,
    this.reached = false,
    this.failed = false,
  });
  final int maxDurationSec;
  final bool reached;
  final bool failed;
}

class RecordingState {
  const RecordingState({
    this.active = false,
    this.paused = false,
    this.elapsedSec = 0,
    this.path,
    this.boundary = const RecordingBoundary(),
  });

  final bool active;
  final bool paused;
  final int elapsedSec;

  final String? path;
  final RecordingBoundary boundary;

  RecordingState copyWith({
    bool? active,
    bool? paused,
    int? elapsedSec,
    String? path,
    RecordingBoundary? boundary,
  }) => RecordingState(
    active: active ?? this.active,
    paused: paused ?? this.paused,
    elapsedSec: elapsedSec ?? this.elapsedSec,
    path: path ?? this.path,
    boundary: boundary ?? this.boundary,
  );
}

/// Drives the recording screen: elapsed timer + live amplitude levels.
class RecordingController extends Notifier<RecordingState> {
  Timer? _ticker;
  StreamSubscription<Amplitude>? _ampSub;
  StreamSubscription<RecordingProgress>? _progressSub;
  LiveRecording? _live;
  bool get liveStarted => _live != null;
  bool _starting = false;
  int _generation = 0;

  static const _idleLevel = .05;
  late ValueNotifier<double> _waveformLevel;

  /// Peak changes drive the painter without notifying recording state readers.
  ValueListenable<double> get waveformLevel => _waveformLevel;

  @override
  RecordingState build() {
    _waveformLevel = ValueNotifier(_idleLevel);
    ref.onDispose(() {
      _teardown();
      _waveformLevel.dispose();
      unawaited(_live?.cancel());
    });
    return const RecordingState();
  }

  Future<bool> start() async {
    if (_starting || state.path != null) return true;
    _starting = true;
    try {
      return await _startCapture();
    } finally {
      _starting = false;
    }
  }

  Future<bool> _startCapture() async {
    final generation = _generation;
    final recorder = ref.read(audioRecorderProvider);
    // Both checks are local. Neither device access nor a byte budget may
    // be inferred from the previous screen's settings.
    final (granted, settings) = await (
      recorder.hasPermission(),
      ref.read(settingsControllerProvider.notifier).readCurrent(),
    ).wait;
    if (!granted || !ref.mounted || generation != _generation) return false;
    final preferences = ref
        .read(settingsRepositoryProvider)
        .speechPreferences()
        .then<SpeechPreferences?>((v) => v, onError: (Object _) => null);
    final limits = RecordingLimits.fromSettings(settings);
    final path = await recorder.start(maxBytes: limits.maxBytes);
    if (!ref.mounted || generation != _generation) {
      await recorder.cancel();
      return false;
    }
    // Let Stop and hold-release work as soon as the device is recording.
    // The local file includes the samples captured while preferences load.
    unawaited(_attachLiveRecording(preferences, settings, path, generation));
    _waveformLevel.value = _idleLevel;
    state = RecordingState(
      active: true,
      path: path,
      boundary: RecordingBoundary(maxDurationSec: limits.maxDurationSec),
    );

    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (state.active && !state.paused) {
        state = state.copyWith(
          elapsedSec: (state.elapsedSec + 1).clamp(0, limits.maxDurationSec),
        );
      }
    });
    _ampSub = recorder.amplitudeStream().listen(_onAmplitude);
    _progressSub = recorder.progressStream.listen(_onProgress);
    return true;
  }

  Future<void> _attachLiveRecording(
    Future<SpeechPreferences?> preferences,
    AppSettings settings,
    String path,
    int generation,
  ) async {
    final speech = await preferences;
    // Stop can win this race. In that case the file route owns the entire
    // take and a delayed keychain response must never open another upload.
    if (!ref.mounted || generation != _generation || !state.active) return;
    if (speech == null || !LiveRecording.supported(settings, speech)) return;
    _live = LiveRecording(
      path,
      settings,
      speech,
      ref.read(settingsRepositoryProvider).apiKey(settings.asrProvider),
    );
  }

  void _onProgress(RecordingProgress progress) {
    final boundary = state.boundary;
    final elapsed = progress.elapsedSec.clamp(0, boundary.maxDurationSec);
    final active = !progress.stopped;
    final paused = progress.stopped || state.paused;
    final sameBoundary =
        boundary.reached == progress.limited &&
        boundary.failed == progress.failed;
    if (progress.stopped) _ticker?.cancel();
    if (sameBoundary &&
        state.active == active &&
        state.paused == paused &&
        state.elapsedSec == elapsed) {
      return;
    }
    state = state.copyWith(
      active: active,
      paused: paused,
      elapsedSec: elapsed,
      boundary: sameBoundary
          ? boundary
          : RecordingBoundary(
              maxDurationSec: boundary.maxDurationSec,
              reached: progress.limited,
              failed: progress.failed,
            ),
    );
  }

  void _onAmplitude(Amplitude amp) {
    if (!state.active || state.paused) return;
    // Map dBFS (~ -45..0) to a 0..1 height.
    _waveformLevel.value = ((amp.current + 45) / 45).clamp(_idleLevel, 1.0);
  }

  Future<void> togglePause() async {
    if (!state.active) return;
    final generation = _generation;
    final pausing = !state.paused;
    final recorder = ref.read(audioRecorderProvider);
    await (pausing ? recorder.pause() : recorder.resume());
    if (ref.mounted && generation == _generation && state.active) {
      state = state.copyWith(paused: pausing);
    }
  }

  /// Never leave the microphone running after the finger reaches Pause.
  /// If the device rejects pausing, keep the take for local review.
  Future<bool> pauseHold() async {
    if (!state.active || state.paused) return true;
    final generation = _generation;
    try {
      await togglePause();
      return true;
    } catch (_) {
      if (ref.mounted && generation == _generation) await finishHold();
      return false;
    }
  }

  // Save the native stop result for a single handoff or a local discard.
  String? _finished;

  Future<void> finishHold({bool transcribe = false}) async {
    final generation = _generation;
    final path = await ref.read(audioRecorderProvider).stop();
    if (!ref.mounted || generation != _generation) return;
    if (path == null) throw StateError('Missing recording');
    _teardown();
    _finished = path;
    if (transcribe) _live?.endInput();
    state = state.copyWith(active: false, paused: true);
  }

  /// Stops and returns (path, durationSec), or null if nothing was captured.
  Future<({String path, int durationSec, RecordingTranscript? live})?>
  stop() async {
    final recorder = ref.read(audioRecorderProvider);
    final duration = state.elapsedSec;
    final path = _finished ?? await recorder.stop();
    _finished = null;
    _teardown();
    final live = _live;
    _live = null;
    state = const RecordingState();
    if (path == null) {
      await live?.cancel();
      return null;
    }
    final transcript = await live?.finish();
    return (
      path: path,
      durationSec: duration < 1 ? 1 : duration,
      live: transcript,
    );
  }

  Future<void> cancel() async {
    _generation++;
    final live = _live;
    _live = null;
    await live?.cancel();
    final finished = _finished;
    if (finished == null) {
      await ref.read(audioRecorderProvider).cancel();
    } else {
      await ref
          .read(audioCacheManagerProvider)
          .discard(
            ManagedAudioFile(
              path: finished,
              ownership: AudioOwnership.temporary,
            ),
          );
      _finished = null;
    }
    _teardown();
    state = const RecordingState();
  }

  void _teardown() {
    _generation++;
    _ticker?.cancel();
    _ticker = null;
    _ampSub?.cancel();
    _ampSub = null;
    _progressSub?.cancel();
    _progressSub = null;
  }
}

final recordingControllerProvider =
    NotifierProvider<RecordingController, RecordingState>(
      RecordingController.new,
    );
