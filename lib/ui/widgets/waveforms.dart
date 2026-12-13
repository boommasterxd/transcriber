import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import 'voice_ribbon.dart';

/// Seekable track with a stationary ribbon and a moving progress boundary.
class PlayerWave extends StatelessWidget {
  const PlayerWave({
    super.key,
    required this.progress,
    required this.label,
    required this.semanticFormatterCallback,
    this.onSeek,
    this.playing = false,
  });

  // Keep the fill smooth on wide screens without repainting subpixel changes.
  static const progressSteps = 1024;

  final double progress;
  final bool playing;
  final String label;
  final SemanticFormatterCallback semanticFormatterCallback;
  final ValueChanged<double>? onSeek;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Focus(
      canRequestFocus: false,
      includeSemantics: false,
      child: Builder(builder: _track),
    ),
  );

  Widget _track(BuildContext context) {
    const inset = EdgeInsets.symmetric(horizontal: 10);
    final focused = Focus.of(context).hasFocus;
    return Container(
      height: 48,
      // Keep the decorator mounted. Inserting a parent on focus recreates the
      // slider and drops keyboard focus before the first arrow key.
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: focused
            ? Border.all(color: context.palette.action, width: 2)
            : null,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Padding(
            padding: inset,
            child: _PlaybackFill(
              duration: playing ? AppTheme.motion(context, 180) : Duration.zero,
              progress: progress,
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
              value: progress,
              label: label,
              semanticFormatterCallback: semanticFormatterCallback,
              onChanged: onSeek,
            ),
          ),
        ],
      ),
    );
  }
}

/// The painter consumes the animation directly. Seeking remains immediate
/// while paused, and the accessibility slider always exposes real positions.
class _PlaybackFill extends ImplicitlyAnimatedWidget {
  const _PlaybackFill({required this.progress, required super.duration});

  final double progress;

  @override
  ImplicitlyAnimatedWidgetState<_PlaybackFill> createState() =>
      _PlaybackFillState();
}

class _PlaybackFillState extends ImplicitlyAnimatedWidgetState<_PlaybackFill> {
  Tween<double>? _value;
  late Animation<double> _progress;

  @override
  void forEachTween(TweenVisitor<dynamic> visitor) {
    _value = visitor(
      _value,
      widget.progress,
      (value) => Tween<double>(begin: value as double),
    ) as Tween<double>?;
  }

  @override
  void didUpdateTweens() {
    _progress = _value!.animate(animation);
  }

  @override
  Widget build(BuildContext context) => VoiceRibbon.track(progress: _progress);
}

/// Decorative levels before the microphone opens or after capture stops.
enum WaveStandby { idle, waiting }

/// Follow the last few microphone readings with a fast attack and soft release.
class RecordWave extends StatefulWidget {
  const RecordWave({
    super.key,
    required this.levels,
    required this.paused,
    this.height = 96,
    this.standby,
  });

  final WaveStandby? standby;
  final List<double> levels;
  final bool paused;
  final double height;

  @override
  State<RecordWave> createState() => _RecordWaveState();
}

class _RecordWaveState extends State<RecordWave>
    with SingleTickerProviderStateMixin {
  late final _meter = AnimationController(vsync: this, value: _amplitude);
  bool _reduceMotion = false;

  double get _amplitude {
    if (widget.standby == WaveStandby.idle) return 1;
    if (widget.standby == WaveStandby.waiting) return .6;
    final samples = widget.levels;
    var peak = 0.0;
    for (var i = 0; i < math.min(samples.length, 4); i++) {
      final level = samples[samples.length - i - 1].clamp(0.0, 1.0);
      peak = math.max(peak, level * (1 - i * .16));
    }
    return .14 + .86 * math.sqrt(peak);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion) _meter.value = _amplitude;
  }

  @override
  void didUpdateWidget(RecordWave oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.paused) {
      _meter.stop();
    } else if (oldWidget.paused ||
        oldWidget.levels != widget.levels ||
        oldWidget.standby != widget.standby) {
      final next = _amplitude;
      if (_reduceMotion) {
        _meter.value = next;
      } else {
        _meter.animateTo(
          next,
          duration: Duration(milliseconds: next > _meter.value ? 95 : 215),
          curve: Curves.easeOut,
        );
      }
    }
  }

  @override
  void dispose() {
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
