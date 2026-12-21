import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../services/audio/playback_levels.dart';
import 'playback_meter.dart';
import 'voice_level.dart';
import 'voice_ribbon.dart';

/// Seekable track with independent loudness and progress animation.
class PlayerWave extends StatefulWidget {
  const PlayerWave({
    super.key,
    required this.progress,
    required this.semantics,
    this.onSeek,
    this.playing = false,
    this.levels,
  });

  static const progressSteps = 1024;

  final double progress;
  final bool playing;
  final PlaybackLevels? levels;
  final ({String label, SemanticFormatterCallback format}) semantics;
  final ValueChanged<double>? onSeek;

  @override
  State<PlayerWave> createState() => _PlayerWaveState();
}

class _PlayerWaveState extends State<PlayerWave>
    with SingleTickerProviderStateMixin {
  late final _meter = PlaybackMeter(this);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMeter();
  }

  @override
  void didUpdateWidget(PlayerWave oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncMeter();
  }

  void _syncMeter() {
    final visible = TickerMode.valuesOf(context).enabled;
    final motion = AppTheme.motion(context) > Duration.zero;
    _meter.update(
      motion ? widget.levels : null,
      playing: visible && widget.playing,
    );
  }

  @override
  void dispose() {
    _meter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    includeSemantics: false,
    child: Builder(builder: _track),
  );

  Widget _track(BuildContext context) {
    const inset = EdgeInsets.symmetric(horizontal: 10);
    final focused = Focus.of(context).hasFocus;
    final duration = AppTheme.motion(context);
    return Container(
      height: 48,
      // An absent decoration changes the Slider's ancestor tree on focus.
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: focused ? context.palette.focusBorder : null,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Padding(
            padding: isDesktop
                ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
                : inset,
            child: widget.playing && duration > Duration.zero
                ? _PlaybackFill(
                    progress: widget.progress,
                    duration: duration,
                    level: _meter,
                  )
                : VoiceRibbon.track(
                    progress: AlwaysStoppedAnimation(widget.progress),
                    level: _meter,
                  ),
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              // Keep native touch, keyboard and accessibility seeking. The
              // ribbon itself paints the only progress indication.
              trackHeight: 0,
              thumbShape: SliderComponentShape.noThumb,
              overlayShape: SliderComponentShape.noOverlay,
              showValueIndicator: ShowValueIndicator.never,
            ),
            child: Slider(
              padding: inset,
              value: widget.progress,
              label: widget.semantics.label,
              semanticFormatterCallback: widget.semantics.format,
              onChanged: widget.onSeek,
            ),
          ),
        ],
      ),
    );
  }
}

/// Interpolate the visual fill while the native slider exposes the real time.
class _PlaybackFill extends ImplicitlyAnimatedWidget {
  const _PlaybackFill({
    required this.progress,
    required super.duration,
    required this.level,
  });

  final double progress;
  final ValueListenable<double> level;

  @override
  ImplicitlyAnimatedWidgetState<_PlaybackFill> createState() =>
      _PlaybackFillState();
}

class _PlaybackFillState extends ImplicitlyAnimatedWidgetState<_PlaybackFill> {
  Tween<double>? _value;
  late final _progress = animation.drive(_value!);
  VoiceRibbon? _track;

  @override
  void forEachTween(TweenVisitor<dynamic> visitor) {
    _value = visitor(
      _value,
      widget.progress,
      (value) => Tween<double>(begin: value as double),
    ) as Tween<double>?;
  }

  @override
  Widget build(BuildContext context) {
    // Both signals repaint directly. Retain the painter's cached path when
    // position notifications retarget the same progress tween.
    final track = _track;
    if (track != null && track.level == widget.level) return track;
    return _track = VoiceRibbon.track(progress: _progress, level: widget.level);
  }
}

enum WaveStandby { idle, waiting }

/// Follow the microphone with a fast attack and soft release.
class RecordWave extends StatefulWidget {
  const RecordWave({
    super.key,
    required this.level,
    required this.paused,
    this.height = 96,
    this.standby,
  });

  final WaveStandby? standby;
  final ValueListenable<double> level;
  final bool paused;
  final double height;

  @override
  State<RecordWave> createState() => _RecordWaveState();
}

class _RecordWaveState extends State<RecordWave>
    with SingleTickerProviderStateMixin {
  late final _meter = AnimationController(
    vsync: this,
    upperBound: compactVoicePeak,
    value: _amplitude,
  );
  bool _reduceMotion = false;

  double get _amplitude {
    if (widget.standby == WaveStandby.idle) return 1;
    if (widget.standby == WaveStandby.waiting) return .6;
    if (_reduceMotion) return .67;
    // The animation handles release. Holding earlier peaks here makes the
    // response depend on how often the platform delivers microphone data.
    return voiceAmplitude(
      widget.level.value,
      peak: widget.height < VoiceRibbon.compactHeight ? compactVoicePeak : 1,
    );
  }

  @override
  void initState() {
    super.initState();
    widget.level.addListener(_followLevel);
  }

  void _followLevel() {
    if (widget.paused || _reduceMotion || widget.standby != null) return;
    _moveMeter();
  }

  void _moveMeter() {
    final next = _amplitude;
    if (_reduceMotion) {
      _meter.value = next;
      return;
    }
    _meter.animateTo(
      next,
      duration: voiceResponse(_meter.value, next),
      curve: Curves.easeOut,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion == reduced) return;
    _reduceMotion = reduced;
    _meter.value = _amplitude;
  }

  @override
  void didUpdateWidget(RecordWave oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.level != oldWidget.level) {
      oldWidget.level.removeListener(_followLevel);
      widget.level.addListener(_followLevel);
    }
    if (widget.paused) {
      _meter.stop();
    } else if (oldWidget.paused ||
        oldWidget.height != widget.height ||
        oldWidget.level != widget.level ||
        oldWidget.standby != widget.standby) {
      _moveMeter();
    }
  }

  @override
  void dispose() {
    widget.level.removeListener(_followLevel);
    _meter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => VoiceRibbon.live(
    level: _meter.view,
    height: widget.height,
    paused: widget.paused,
    stationary: widget.standby == WaveStandby.idle,
  );
}
