import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/hover_icon.dart';

/// Runs only while visible. Painters can listen directly without rebuilding UI.
class MotionLoop extends StatefulWidget {
  const MotionLoop({
    super.key,
    required this.period,
    required this.builder,
    this.enabled = true,
  });

  final Duration period;
  final Widget Function(Animation<double>) builder;
  final bool enabled;

  @override
  State<MotionLoop> createState() => _MotionLoopState();
}

class _MotionLoopState extends State<MotionLoop>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(vsync: this);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _synchronize();
  }

  @override
  void didUpdateWidget(MotionLoop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.period != oldWidget.period) _clock.stop();
    if (widget.enabled != oldWidget.enabled || !_clock.isAnimating) {
      _synchronize();
    }
  }

  void _synchronize() {
    final enabled =
        widget.enabled &&
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    if (enabled == _clock.isAnimating) return;
    if (enabled) {
      _clock.repeat(period: widget.period);
    } else {
      _clock.stop();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_clock.view);
}

/// The adjacent label or the optional [label] announces the operation once.
class BusyDots extends StatelessWidget {
  const BusyDots({
    super.key,
    this.label,
    this.color,
    this.width = 26,
    this.animation,
  });

  final String? label;
  final Color? color;
  final double width;
  final Animation<double>? animation;

  @override
  Widget build(BuildContext context) {
    final ink = color ?? context.palette.action;
    Widget dots(Animation<double> time) => CustomPaint(
      size: Size(width, width * .72),
      painter: _DotsPainter(time, ink),
    );
    final indicator = MediaQuery.disableAnimationsOf(context)
        ? MotionIcon(AppIcons.hourglass, color: ink, size: width * .8)
        : animation == null
        ? MotionLoop(period: AppMotion.indicators, builder: dots)
        : dots(animation!);
    return Semantics(
      liveRegion: label != null,
      label: label,
      excludeSemantics: true,
      child: RepaintBoundary(child: indicator),
    );
  }
}

class _DotsPainter extends CustomPainter {
  _DotsPainter(this.time, this.color) : super(repaint: time);

  final Animation<double> time;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final brush = Paint();
    for (var index = 0; index < 3; index++) {
      final phase = (time.value - index * .135) % 1;
      final pulse = math.sin(math.min(phase * 1.55, 1) * math.pi);
      final lift = pulse * pulse;
      brush.color = color.withValues(alpha: .48 + .52 * lift);
      canvas.drawCircle(
        Offset(size.width * (index + .5) / 3, size.height * (.63 - lift * .3)),
        size.width * (.095 + .023 * lift),
        brush,
      );
    }
  }

  @override
  bool shouldRepaint(_DotsPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.time != time;
}
