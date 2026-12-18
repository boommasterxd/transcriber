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
  DesktopWaveCapture? _desktop;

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
    if (generation != _generation) throw StateError('Recording was cancelled.');
    final startedPath = await _startCapture(path, limits.captureBytes);
    if (generation != _generation) {
      await _discardCapture();
      await _cacheManager.discard(
        ManagedAudioFile(
          path: startedPath,
          ownership: AudioOwnership.temporary,
        ),
      );
      throw StateError('Recording was cancelled.');
    }
    _currentPath = startedPath;
    _startPolling();
    return startedPath;
  }

  Future<String> _startCapture(String path, int maxBytes) async {
    if (isDesktop) {
      final take = DesktopWaveCapture(DesktopMicrophone(_recorder));
      await take.start(path, maxBytes);
      _desktop = take;
      return path;
    }
    return await _channel.invokeMethod<String>('start', {
          'path': path,
          'maxBytes': maxBytes,
        }) ??
        path;
  }

  Future<void> _discardCapture({bool disposing = false}) async {
    if (isDesktop) {
      final take = _desktop;
      _desktop = null;
      await take?.stop(discard: true);
    } else {
      await _channel.invokeMethod<void>(disposing ? 'dispose' : 'cancel');
    }
  }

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
        ? await _desktop?.change(pausing: pausing)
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
          ? _desktop?.progress()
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
    if (isDesktop) await _desktop?.stop();
    final path = isDesktop
        ? _currentPath
        : await _channel.invokeMethod<String>('stop');
    if (generation != _generation) return path;
    final resolved = path ?? _currentPath;
    _generation++;
    _stopPolling();
    _currentPath = null;
    _desktop = null;
    return resolved;
  }

  /// Cancels and discards the current recording.
  Future<void> cancel() async {
    _generation++;
    final path = _currentPath;
    await _discardCapture();
    _stopPolling();
    _currentPath = null;
    if (path != null) {
      await _cacheManager.discard(
        ManagedAudioFile(path: path, ownership: AudioOwnership.temporary),
      );
    }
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
