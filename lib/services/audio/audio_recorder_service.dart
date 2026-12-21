import 'dart:async';

import 'package:flutter/services.dart';
import 'package:record/record.dart';

import '../../core/platform.dart';
import '../remote/remote_audio_limits.dart';
import '../storage/audio_cache_manager.dart';
import '../storage/managed_audio_file.dart';
import 'desktop_microphone.dart';
import 'desktop_wave_capture.dart';
import 'recording_limits.dart';

class RecordingProgress {
  const RecordingProgress({
    required this.dataBytes,
    this.stopped = false,
    this.limited = false,
    this.failed = false,
  });

  final int dataBytes;
  final bool stopped;
  final bool limited;
  final bool failed;
  int get elapsedSec => dataBytes ~/ RecordingLimits.bytesPerSecond;
}

/// Captures provider-compatible mono WAV in the app-owned recording cache.
class AudioRecorderService {
  AudioRecorderService({
    AudioCacheManager? cacheManager,
    Future<String> Function()? recordingDestination,
    Timer Function(Duration, void Function(Timer))? periodicTimer,
  }) : _cacheManager = cacheManager ?? AudioCacheManager() {
    _recordingDestination =
        recordingDestination ?? _cacheManager.recordingDestination;
    _periodicTimer = periodicTimer ?? Timer.periodic;
  }

  final AudioRecorder _recorder = AudioRecorder();
  static const _channel = MethodChannel('app/recording');
  final AudioCacheManager _cacheManager;
  late final Future<String> Function() _recordingDestination;
  late final Timer Function(Duration, void Function(Timer)) _periodicTimer;
  final _progress = StreamController<RecordingProgress>.broadcast();
  final _amplitudes = StreamController<Amplitude>.broadcast();
  Timer? _poller;
  bool _polling = false;
  int _generation = 0;
  String? _currentPath;
  ({DesktopWaveCapture take, void Function() release})? _desktop;

  Stream<RecordingProgress> get progressStream => _progress.stream;

  Future<bool> hasPermission() => _recorder.hasPermission(request: false);

  /// Starts a new recording and returns the destination path.
  Future<String> start({int maxBytes = maxRemoteAudioBytes}) async {
    if (_currentPath != null) throw StateError('A recording already exists.');
    final limits = RecordingLimits(maxBytes);
    if (limits.maxDurationSec < 1 || maxBytes > maxRemoteAudioBytes) {
      throw ArgumentError.value(maxBytes, 'maxBytes');
    }
    final generation = ++_generation;
    final path = await _recordingDestination();
    _checkGeneration(generation);
    if (isDesktop) return _startDesktop(path, limits.captureBytes, generation);
    final startedPath =
        await _channel.invokeMethod<String>('start', {
          'path': path,
          'maxBytes': limits.captureBytes,
        }) ??
        path;
    if (generation != _generation) {
      await _discardCapture();
      await _discardFile(startedPath);
      throw StateError('Recording was cancelled.');
    }
    _currentPath = startedPath;
    _startPolling();
    return startedPath;
  }

  void _checkGeneration(int generation) {
    if (generation != _generation) throw StateError('Recording was cancelled.');
  }

  Future<String> _startDesktop(String path, int bytes, int generation) async {
    final release = await _cacheManager.reserveDesktopRecording(path, bytes);
    DesktopWaveCapture? started;
    try {
      _checkGeneration(generation);
      final take = DesktopWaveCapture(DesktopMicrophone(() => _recorder));
      await take.start(path, bytes);
      started = take;
      _checkGeneration(generation);
      _startPolling();
      _desktop = (take: take, release: release);
      _currentPath = path;
      return path;
    } on Object {
      // Only a successful start owns the exclusive destination. A late
      // completion must never stop or release a newer generation's take.
      try {
        await started?.stop(discard: true);
      } finally {
        release();
        if (started != null) await _discardFile(path);
      }
      rethrow;
    }
  }

  Future<void> _closeDesktop({required bool discard}) async {
    final session = _desktop;
    if (session == null) return;
    try {
      await session.take.stop(discard: discard);
    } finally {
      session.release();
      if (_desktop?.take == session.take) _desktop = null;
    }
  }

  Future<void> _discardCapture({bool disposing = false}) async {
    if (isDesktop) {
      await _closeDesktop(discard: true);
    } else {
      await _channel.invokeMethod<void>(disposing ? 'dispose' : 'cancel');
    }
  }

  Future<void> _discardFile(String path) => _cacheManager.discard(
    ManagedAudioFile(path: path, ownership: AudioOwnership.temporary),
  );

  void _startPolling() {
    if (_poller != null) return;
    _poller = _periodicTimer(
      const Duration(milliseconds: 120),
      (timer) => unawaited(_pollProgress(timer)),
    );
  }

  void _stopPolling() {
    _poller?.cancel();
    _poller = null;
  }

  Future<void> pause() => _changeCapture(pausing: true);
  Future<void> resume() => _changeCapture(pausing: false);

  Future<void> _changeCapture({required bool pausing}) async {
    final generation = _generation;
    final method = pausing ? 'pause' : 'resume';
    final changed = isDesktop
        ? await _desktop?.take.change(pausing: pausing)
        : await _channel.invokeMethod<bool>(method);
    if (changed != true) {
      throw StateError('Unable to change recording state.');
    }
    if (generation != _generation || _currentPath == null) return;
    if (pausing) {
      _stopPolling();
    } else {
      _startPolling();
    }
  }

  Future<void> _pollProgress(Timer timer) async {
    if (_polling || !identical(timer, _poller)) return;
    final generation = _generation;
    _polling = true;
    try {
      final values = isDesktop
          ? _desktop?.take.progress()
          : await _channel.invokeMapMethod<String, dynamic>('progress');
      if (values == null || generation != _generation || _currentPath == null) {
        return;
      }
      final stopped = values['stopped'] == true;
      if (!stopped && !identical(timer, _poller)) return;
      _progress.add(
        RecordingProgress(
          dataBytes: values['bytes'] as int,
          stopped: stopped,
          limited: values['limited'] == true,
          failed: values['failed'] == true,
        ),
      );
      final level = values['level'] as double;
      _amplitudes.add(Amplitude(current: level * 45 - 45, max: 0));
      if (stopped) _stopPolling();
    } catch (_) {
      // Native capture remains bounded even if the channel is unavailable.
    } finally {
      _polling = false;
    }
  }

  /// Stops recording and returns the finished file path (or null on failure).
  Future<String?> stop() async {
    final generation = _generation;
    if (isDesktop) {
      try {
        await _closeDesktop(discard: false);
      } on Object {
        if (generation == _generation) await cancel();
        rethrow;
      }
      if (generation != _generation) return null;
    }
    final path = isDesktop
        ? _currentPath
        : await _channel.invokeMethod<String>('stop');
    if (generation != _generation) return path;
    final resolved = path ?? _currentPath;
    _generation++;
    _stopPolling();
    _currentPath = null;
    return resolved;
  }

  /// Cancels and discards the current recording.
  Future<void> cancel() async {
    final generation = ++_generation;
    final path = _currentPath;
    await _discardCapture();
    if (generation != _generation) return;
    _stopPolling();
    _currentPath = null;
    if (path != null) await _discardFile(path);
  }

  /// Live amplitude stream (dBFS) for the waveform visualization.
  Stream<Amplitude> amplitudeStream() => _amplitudes.stream;

  Future<void> dispose() async {
    _generation++;
    _stopPolling();
    try {
      if (_currentPath != null) await _discardCapture(disposing: true);
    } on PlatformException {
      // Native cleanup releases capture before reporting finalization errors.
    } finally {
      _currentPath = null;
      await _progress.close();
      await _amplitudes.close();
      await _recorder.dispose();
    }
  }
}
