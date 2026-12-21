import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:audioplayers_platform_interface/audioplayers_platform_interface.dart';
import 'package:just_audio/just_audio.dart';
import 'package:uuid/uuid.dart';

import '../../core/platform.dart';

typedef DetailAudioPlayerFactory = DetailAudioPlayerPort Function();

abstract interface class DetailAudioPlayerPort {
  Stream<Duration> get positionStream;

  Stream<DetailPlaybackState> get playbackStateStream;

  Future<Duration?> load(String path);

  Future<void> play();

  Future<void> pause();

  Future<void> seek(Duration position);

  Future<void> dispose();
}

class DetailPlaybackState {
  const DetailPlaybackState({required this.playing, required this.completed});

  final bool playing;
  final bool completed;
}

DetailAudioPlayerPort createDefaultDetailAudioPlayer() =>
    isDesktop ? DesktopAudioPlayer() : _JustAudioPlayerPort(AudioPlayer());

class _JustAudioPlayerPort implements DetailAudioPlayerPort {
  _JustAudioPlayerPort(this._player);

  final AudioPlayer _player;

  @override
  Stream<Duration> get positionStream => _player.positionStream;

  @override
  Stream<DetailPlaybackState> get playbackStateStream =>
      _player.playerStateStream.map(
        (state) => DetailPlaybackState(
          playing: state.playing,
          completed: state.processingState == ProcessingState.completed,
        ),
      );

  @override
  Future<Duration?> load(String path) => _player.setFilePath(path);

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> dispose() => _player.dispose();
}

/// Bound to one local file. Linux uses GStreamer and Windows uses Media
/// Foundation. Subscribe before loading because preparation may finish inline.
final class DesktopAudioPlayer implements DetailAudioPlayerPort {
  static final _initialization = GlobalAudioplayersPlatformInterface.instance
      .init();
  final _player = AudioplayersPlatformInterface.instance;
  final _id = const Uuid().v4();
  final _position = StreamController<Duration>.broadcast();
  final _playback = StreamController<DetailPlaybackState>.broadcast();
  final _prepared = Completer<bool>();
  Completer<bool>? _seekComplete;
  StreamSubscription<AudioEvent>? _events;
  Timer? _timer;
  bool _polling = false;
  bool _created = false;
  bool _disposed = false;
  int _revision = 0;

  @override
  Stream<Duration> get positionStream => _position.stream;

  @override
  Stream<DetailPlaybackState> get playbackStateStream => _playback.stream;

  @override
  Future<Duration?> load(String path) async {
    if (!File(path).isAbsolute) {
      throw const FormatException('Expected a local path');
    }
    await _initialization;
    if (_disposed) return null;
    await _player.create(_id);
    _created = true;
    if (_disposed) {
      await _player.dispose(_id);
      return null;
    }
    _events = _player
        .getEventStream(_id)
        .listen(_onEvent, onError: (Object _) => _onFailure());
    await _player.setReleaseMode(_id, ReleaseMode.stop);
    if (_disposed) return null;
    await _player.setSourceUrl(_id, Uri.file(path).toString(), isLocal: false);
    if (!await _prepared.future.timeout(const Duration(seconds: 8))) {
      throw const FileSystemException('Audio unavailable');
    }
    if (_disposed) return null;
    final millis = await _player.getDuration(_id);
    return millis == null ? null : Duration(milliseconds: max(0, millis));
  }

  void _onEvent(AudioEvent event) {
    if (_disposed) return;
    if (event.eventType == AudioEventType.prepared && !_prepared.isCompleted) {
      _prepared.complete(event.isPrepared == true);
    } else if (event.eventType == AudioEventType.seekComplete) {
      _finishSeek(true);
    } else if (event.eventType == AudioEventType.complete) {
      _finishSeek(false);
      _setPlaying(false, completed: true);
    }
  }

  void _onFailure() {
    _finishSeek(false);
    if (!_prepared.isCompleted) _prepared.complete(false);
    if (!_disposed) _setPlaying(false);
  }

  @override
  Future<void> play() async {
    await _player.resume(_id);
    if (!_disposed) _setPlaying(true);
  }

  @override
  Future<void> pause() async {
    await _player.pause(_id);
    if (!_disposed) _setPlaying(false);
  }

  void _setPlaying(bool playing, {bool completed = false}) {
    _timer?.cancel();
    _revision++;
    if (playing) {
      _timer = Timer.periodic(
        const Duration(milliseconds: 120),
        (_) => unawaited(_poll(_revision)),
      );
    }
    _playback.add(DetailPlaybackState(playing: playing, completed: completed));
  }

  Future<void> _poll(int revision) async {
    if (_polling || _seekComplete != null) return;
    _polling = true;
    try {
      final millis = await _player.getCurrentPosition(_id);
      if (millis != null && revision == _revision && !_disposed) {
        _position.add(Duration(milliseconds: millis));
      }
    } on Exception {
      if (!_disposed && revision == _revision) _onFailure();
    } finally {
      _polling = false;
    }
  }

  @override
  Future<void> seek(Duration position) async {
    final revision = ++_revision;
    // The method result only acknowledges the request. GStreamer drops a
    // second seek before the first one finishes. Keep the UI's latest target
    // queued until the native transport is ready to accept it.
    final done = _seekComplete = Completer<bool>();
    try {
      await _player.seek(_id, position);
      if (!await done.future.timeout(const Duration(seconds: 2))) {
        throw StateError('Playback interrupted');
      }
      if (!_disposed && revision == _revision) _position.add(position);
    } finally {
      if (identical(_seekComplete, done)) _seekComplete = null;
    }
  }

  void _finishSeek(bool applied) {
    _seekComplete?.complete(applied);
    _seekComplete = null;
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _finishSeek(false);
    _timer?.cancel();
    if (!_prepared.isCompleted) _prepared.complete(false);
    await _events?.cancel();
    await _position.close();
    await _playback.close();
    if (_created) await _player.dispose(_id);
  }
}
