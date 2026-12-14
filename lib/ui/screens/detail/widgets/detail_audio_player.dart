import 'dart:async';
import 'dart:io';

import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatting.dart';
import '../../../widgets/glass.dart';
import '../../../widgets/motion.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/state_message.dart';
import '../../../widgets/waveforms.dart';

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
    _JustAudioPlayerPort(AudioPlayer());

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

/// Audio player with a seekable waveform and recovery for inaccessible audio.
class DetailAudioPlayer extends StatefulWidget {
  const DetailAudioPlayer({
    super.key,
    required this.audioPath,
    required this.durationSec,
    this.playerFactory = createDefaultDetailAudioPlayer,
  });

  /// Null while the processing run is still preparing the retained file.
  final String? audioPath;
  final int durationSec;
  final DetailAudioPlayerFactory playerFactory;

  @override
  State<DetailAudioPlayer> createState() => _DetailAudioPlayerState();
}

class _DetailAudioPlayerState extends State<DetailAudioPlayer> {
  DetailAudioPlayerPort? _player;
  Future<DetailAudioPlayerPort?>? _initialization;
  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<DetailPlaybackState>? _playbackSubscription;
  Future<void>? _completionOperation;
  Future<void>? _seekOperation;
  double? _pendingSeek;
  int _sourceGeneration = 0;
  bool? _sourceAvailable;
  bool _preparingPlayback = false;
  bool _playing = false;
  Duration _position = Duration.zero;
  Duration _total = Duration.zero;

  /// Waveform bucket currently filled. Used to throttle rebuilds so the
  /// position stream only triggers a repaint when something visible changes.
  int _bucket = -1;

  Duration get _effectiveTotal {
    if (_total > Duration.zero) return _total;
    if (widget.durationSec <= 0) return Duration.zero;
    return Duration(seconds: widget.durationSec);
  }

  @override
  void initState() {
    super.initState();
    unawaited(_checkSource());
  }

  @override
  void didUpdateWidget(covariant DetailAudioPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.audioPath == widget.audioPath) return;
    _sourceGeneration++;
    _releasePlayer();
    _sourceAvailable = null;
    _preparingPlayback = false;
    _seekOperation = null;
    _pendingSeek = null;
    _playing = false;
    _position = Duration.zero;
    _total = Duration.zero;
    _bucket = -1;
    unawaited(_checkSource());
  }

  Future<void> _checkSource() async {
    final path = widget.audioPath;
    if (path == null) return;
    final generation = _sourceGeneration;
    var present = false;
    try {
      present = await File(path).exists();
    } on FileSystemException {
      // The note remains readable even when its audio is no longer accessible.
    }
    if (_isCurrent(generation)) setState(() => _sourceAvailable = present);
  }

  bool _isCurrent(int generation) => mounted && _sourceGeneration == generation;

  Future<DetailAudioPlayerPort?> _loadPlayer() =>
      _initialization ??= _initialize(_sourceGeneration);

  Future<DetailAudioPlayerPort?> _initialize(int generation) async {
    final path = widget.audioPath;
    if (path == null) return null;
    try {
      final player = _player = widget.playerFactory();
      final duration = await player.load(path);
      if (!_isCurrent(generation)) return null;
      _positionSubscription = player.positionStream.listen((position) {
        if (identical(_player, player)) _handlePosition(position);
      });
      _playbackSubscription = player.playbackStateStream.listen(
        (state) => _handlePlaybackState(player, state),
      );
      setState(() => _total = duration ?? Duration.zero);
      return player;
    } catch (_) {
      if (_isCurrent(generation)) {
        _releasePlayer();
        setState(() => _sourceAvailable = false);
      }
      return null;
    }
  }

  void _handlePosition(Duration position) {
    if (!mounted) return;
    // Skip stream ticks that change neither the time label nor the track.
    final bucket = _bucketFor(position);
    final secondsChanged = position.inSeconds != _position.inSeconds;
    _position = position;
    if (secondsChanged || bucket != _bucket) {
      _bucket = bucket;
      setState(() {});
    }
  }

  void _handlePlaybackState(
    DetailAudioPlayerPort player,
    DetailPlaybackState state,
  ) {
    if (!mounted || !identical(_player, player)) return;
    setState(() {
      _playing = state.playing && !state.completed;
      if (state.completed) {
        _position = Duration.zero;
        _bucket = 0;
      }
    });
    if (state.completed) {
      _completionOperation ??= _resetCompletedPlayback(player).whenComplete(() {
        if (identical(_player, player)) _completionOperation = null;
      });
    }
  }

  Future<void> _resetCompletedPlayback(DetailAudioPlayerPort player) async {
    try {
      await player.seek(Duration.zero);
      if (!mounted || !identical(_player, player)) return;
      await player.pause();
    } catch (_) {
      // Disposal can invalidate an in-flight platform operation.
    }
  }

  int _bucketFor(Duration position) {
    final totalMilliseconds = _effectiveTotal.inMilliseconds;
    if (totalMilliseconds == 0) return 0;
    return ((position.inMilliseconds / totalMilliseconds) *
            PlayerWave.progressSteps)
        .floor();
  }

  @override
  void dispose() {
    _sourceGeneration++;
    _releasePlayer();
    super.dispose();
  }

  void _releasePlayer() {
    final player = _player;
    _player = null;
    _initialization = null;
    _completionOperation = null;
    unawaited(_positionSubscription?.cancel());
    unawaited(_playbackSubscription?.cancel());
    _positionSubscription = null;
    _playbackSubscription = null;
    if (player != null) unawaited(_disposePlayer(player));
  }

  Future<void> _disposePlayer(DetailAudioPlayerPort player) async {
    try {
      await player.dispose();
    } catch (_) {
      // A platform load may still be unwinding during disposal.
    }
  }

  Future<void> _toggle() async {
    if (_sourceAvailable != true || _preparingPlayback) return;
    final generation = _sourceGeneration;
    final player = await _preparePlayback(generation);
    if (!_isCurrent(generation) || player == null) return;
    try {
      await player.play();
    } catch (_) {
      // Playback may be interrupted when the route or source changes.
    }
  }

  Future<DetailAudioPlayerPort?> _preparePlayback(int generation) async {
    setState(() => _preparingPlayback = true);
    try {
      final player = await _loadPlayer();
      await _completionOperation;
      if (player == null || !_isCurrent(generation)) return null;
      if (_playing) {
        await player.pause();
        return null;
      }
      await _seekOperation;
      if (!_isCurrent(generation)) return null;
      if (_effectiveTotal > Duration.zero && _position >= _effectiveTotal) {
        await player.seek(Duration.zero);
      }
      return player;
    } catch (_) {
      return null;
    } finally {
      if (_isCurrent(generation)) setState(() => _preparingPlayback = false);
    }
  }

  void _seek(double fraction) {
    if (_sourceAvailable != true) return;
    // Follow the finger while the platform is still applying the previous seek.
    setState(() => _pendingSeek = fraction.clamp(0.0, 1.0));
    _seekOperation ??= _applySeeks(_sourceGeneration);
  }

  Future<void> _applySeeks(int generation) async {
    try {
      final player = await _loadPlayer();
      await _completionOperation;
      if (player == null) return;
      while (_isCurrent(generation) && _pendingSeek != null) {
        final fraction = _pendingSeek!;
        final target = _effectiveTotal * fraction;
        try {
          await player.seek(target);
          if (_isCurrent(generation)) _position = target;
        } catch (_) {
          // A later input can still be applied if this seek was interrupted.
        }
        if (_pendingSeek == fraction) break;
      }
    } finally {
      if (_isCurrent(generation)) {
        _seekOperation = null;
        setState(() => _pendingSeek = null);
      }
    }
  }

  Widget _playButton(AppPalette palette, AppStrings strings) {
    return IconButton.filled(
      onPressed: _sourceAvailable == true ? _toggle : null,
      tooltip: _playing ? strings.audioPause : strings.audioPlay,
      style:
          IconButton.styleFrom(
            tapTargetSize: MaterialTapTargetSize.padded,
            backgroundColor: palette.action,
            foregroundColor: palette.onAction,
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused)
                  ? BorderSide(color: palette.onAction, width: 2)
                  : null,
            ),
          ),
      icon: MotionSwap(
        value: (_preparingPlayback, _playing),
        child: _preparingPlayback
            ? BusyDots(
                color: palette.onAction,
                width: 22,
                label: strings.loading,
              )
            : Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final strings = AppStrings.of(
      Localizations.localeOf(context).languageCode == 'de'
          ? AppLanguage.de
          : AppLanguage.en,
    );
    final total = _effectiveTotal;
    final progress =
        _pendingSeek ??
        (total == Duration.zero
            ? 0.0
            : (_position.inMicroseconds / total.inMicroseconds).clamp(
                0.0,
                1.0,
              ));
    String positionLabel(double fraction) => formatDuration(
      (fraction * total.inMicroseconds / Duration.microsecondsPerSecond)
          .round(),
    );
    final totalLabel = positionLabel(1);

    return GlassSurface(
      radius: 35,
      padding: const EdgeInsets.fromLTRB(10, 10, 18, 10),
      child: MotionSize(
        alignment: Alignment.center,
        child: MotionPane(
          value: _sourceAvailable == false,
          child: _sourceAvailable == false
              ? Row(
                  children: [
                    const SizedBox(width: 8),
                    Expanded(
                      child: InlineNotice(strings.audioUnavailable, info: true),
                    ),
                    IconButton(
                      tooltip: strings.retry,
                      icon: const Icon(Icons.refresh_rounded),
                      onPressed: () {
                        setState(() => _sourceAvailable = null);
                        unawaited(_checkSource());
                      },
                    ),
                  ],
                )
              : Row(
                  children: [
                    _playButton(palette, strings),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _Timeline(
                        position: positionLabel(progress),
                        total: totalLabel,
                        track: PlayerWave(
                          progress: progress,
                          playing: _playing && _pendingSeek == null,
                          label: strings.audioPosition,
                          semanticFormatterCallback: (fraction) =>
                              strings.audioPositionValue(
                                positionLabel(fraction),
                                totalLabel,
                              ),
                          onSeek:
                              _sourceAvailable == true && total > Duration.zero
                              ? _seek
                              : null,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Keep the track and the play button on the same axis. In a narrow pane the
/// two times share a trailing column so the seek target stays wide enough.
class _Timeline extends StatelessWidget {
  const _Timeline({
    required this.position,
    required this.total,
    required this.track,
  });

  final String position;
  final String total;
  final Widget track;

  @override
  Widget build(BuildContext context) {
    final style = AppTheme.mono(
      color: context.palette.muted,
      size: 13,
      weight: FontWeight.w500,
    );
    final labelSize = MediaQuery.textScalerOf(context).scale(style.fontSize!);
    final elapsed = ExcludeSemantics(
      child: Text(
        // A figure space reserves the extra digit as playback passes 10:00.
        position.padLeft(total.length, '\u2007'),
        style: style.copyWith(color: context.palette.body),
      ),
    );
    final duration = ExcludeSemantics(child: Text(total, style: style));
    return LayoutBuilder(
      builder: (context, bounds) {
        final compact = bounds.maxWidth < 136 + labelSize * total.length * 1.25;
        return Row(
          children: [
            if (!compact) elapsed,
            Expanded(child: track),
            if (compact)
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: bounds.maxWidth * .45),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [elapsed, duration],
                ),
              )
            else
              duration,
          ],
        );
      },
    );
  }
}
