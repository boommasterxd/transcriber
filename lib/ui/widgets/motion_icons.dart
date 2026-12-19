import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/hover_icon.dart';
import '../../core/theme/icon_contours.dart';

// Original Lucide contours in the same 24-unit grid as desktop/pill_icons.h.
// The button owns focus, hit testing and semantics throughout the transition.
class CheckStroke extends StatelessWidget {
  const CheckStroke({
    super.key,
    required this.checked,
    required this.color,
    required this.size,
    this.unchecked,
  });

  final bool checked;
  final Color color;
  final double size;
  final Widget? unchecked;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    // A preference change must also finish a stroke already in flight.
    key: ValueKey(MediaQuery.disableAnimationsOf(context)),
    tween: Tween(end: checked ? 1 : 0),
    duration: AppTheme.motion(context, AppMotion.selection),
    curve: AppMotion.travel,
    child: unchecked,
    builder: (_, progress, previous) => progress == 1
        ? MotionIcon(AppIcons.check, size: size, color: color)
        : SizedBox.square(
            dimension: size,
            child: CustomPaint(
              painter: _CheckPainter(
                previous == null
                    ? progress
                    : const Interval(.24, 1).transform(progress),
                color,
              ),
              child: previous == null || progress >= .4
                  ? null
                  : Opacity(opacity: 1 - progress / .4, child: previous),
            ),
          ),
  );
}

Paint _stroke(Color color) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = 2
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

class _CheckPainter extends CustomPainter {
  const _CheckPainter(this.progress, this.color);
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    // Both legs are diagonal. Walk them at the same speed through the bend.
    final length = progress * 16;
    final first = math.min(length, 5.0);
    final mark = Path()
      ..moveTo(4, 12)
      ..lineTo(4 + first, 12 + first);
    if (length > 5) mark.lineTo(4 + length, 22 - length);
    canvas.scale(size.shortestSide / 24);
    canvas.drawPath(mark, _stroke(color));
  }

  @override
  bool shouldRepaint(_CheckPainter old) =>
      progress != old.progress || color != old.color;
}

/// Keep the animation above the hold gesture's changing Resume key. The
/// painter listens directly so the host button never rebuilds on a frame tick.
class PlaybackSymbol extends StatefulWidget {
  const PlaybackSymbol({super.key, required this.play, this.size, this.button});

  final bool play;
  final double? size;
  final Widget Function(Widget icon)? button;

  @override
  State<PlaybackSymbol> createState() => _PlaybackSymbolState();
}

class _PlaybackSymbolState extends State<PlaybackSymbol>
    with SingleTickerProviderStateMixin {
  double get _target => widget.play ? 1 : 0;
  late final _position = AnimationController(
    vsync: this,
    duration: AppMotion.swap,
    value: _target,
  );
  bool _reduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    if (_reduced) _position.value = _target;
  }

  @override
  void didUpdateWidget(PlaybackSymbol oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.play == oldWidget.play) return;
    if (_reduced) {
      _position.value = _target;
    } else {
      _position.animateTo(_target, curve: AppMotion.fade);
    }
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final icon = Builder(
      builder: (context) {
        final theme = IconTheme.of(context);
        final ink = theme.color ?? Theme.of(context).colorScheme.onSurface;
        return CustomPaint(
          size: Size.square(widget.size ?? theme.size ?? 24),
          painter: _PlaybackPainter(
            _position,
            ink.withValues(alpha: ink.a * (theme.opacity ?? 1)),
          ),
        );
      },
    );
    final symbol = SymbolHover(forward: widget.play, child: icon);
    return widget.button?.call(symbol) ?? symbol;
  }
}

class _PlaybackPainter extends CustomPainter {
  _PlaybackPainter(this.position, this.ink) : super(repaint: position);

  final Animation<double> position;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.shortestSide / 24);
    final t = position.value;
    final left = 10 + 2 * t;
    final right = 14 - 2 * t;
    final y = 4 + 1.6 * t;
    // Bend the two outside contours into the play triangle. The inside
    // edges meet and fade out without overlaying two different symbols.
    final shape = Path()
      ..moveTo(left, y)
      ..quadraticBezierTo(left, 3 + 2.6 * t, 9 + 3 * t, 3 + 2.6 * t)
      ..lineTo(6 + 2 * t, 3 + .27 * t)
      ..quadraticBezierTo(5, 3 - 1.46 * t, 5, 4 + t)
      ..lineTo(5, 20 - t)
      ..quadraticBezierTo(5, 21 + 1.46 * t, 6 + 2 * t, 21 - .27 * t)
      ..lineTo(9 + 3 * t, 21 - 2.6 * t)
      ..quadraticBezierTo(left, 21 - 2.6 * t, left, 24 - y)
      ..moveTo(right, y)
      ..quadraticBezierTo(right, 3 + 2.6 * t, 15 - 3 * t, 3 + 2.6 * t)
      ..lineTo(18 + 2 * t, 3 + 7.27 * t)
      ..quadraticBezierTo(19 + 2 * t, 3 + 7.86 * t, 19 + 2 * t, 4 + 8 * t)
      ..lineTo(19 + 2 * t, 20 - 8 * t)
      ..quadraticBezierTo(19 + 2 * t, 21 - 7.86 * t, 18 + 2 * t, 21 - 7.27 * t)
      ..lineTo(15 - 3 * t, 21 - 2.6 * t)
      ..quadraticBezierTo(right, 21 - 2.6 * t, right, 24 - y);
    final stroke = _stroke(ink);
    insetPauseBars(canvas, stroke, t);
    canvas.drawPath(shape, stroke);
    if (t == 1) return;
    stroke.color = ink.withValues(alpha: ink.a * (1 - t));
    for (final x in [left, right]) {
      canvas.drawLine(Offset(x, y), Offset(x, 24 - y), stroke);
    }
  }

  @override
  bool shouldRepaint(_PlaybackPainter old) =>
      position != old.position || ink != old.ink;
}
