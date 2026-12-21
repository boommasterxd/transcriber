import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import 'app_icons.dart';
import 'app_palette.dart';
import 'app_theme.dart';
import 'hover_intent.dart';
import 'icon_contours.dart';

/// Same layout, direction and semantics as an Icon. The full hit target drives
/// the effect where available, including padding outside the visible glyph.
class MotionIcon extends Icon {
  const MotionIcon(
    super.icon, {
    super.key,
    super.size,
    super.color,
    super.semanticLabel,
  }) : _action = false,
       hoverColor = null;

  /// Only button glyphs change ink. Illustrations and menu items keep theirs.
  const MotionIcon.action(
    super.icon, {
    super.key,
    super.size,
    super.color,
    this.hoverColor,
  }) : _action = true;

  final bool _action;
  final Color? hoverColor;

  IconTint? _tint(BuildContext context, double opacity) {
    if (!_action) return null;
    final ink =
        hoverColor ??
        switch (icon) {
          AppIcons.trash2 ||
          AppIcons.delete ||
          AppIcons.circleMinus => context.palette.coralInk,
          _ => null,
        };
    if (ink == null) return null;
    final hover = HoverIntent.of(context);
    if (hover == null) return null;
    return (active: hover, ink: ink.withValues(alpha: ink.a * opacity));
  }

  @override
  Widget build(BuildContext context) {
    final glyph = icon;
    if (glyph == null) return super.build(context);
    final contour = iconContour(glyph);
    final rtl =
        glyph.matchTextDirection &&
        Directionality.of(context) == TextDirection.rtl;
    final effect =
        _effects[glyph] ?? (contour == null ? _Effect.expand : _Effect.parts);
    if (contour == null) {
      assert(hoverColor == null, 'Tinted icons need a paintable contour.');
      return _TransformIcon(
        effect: effect,
        rtl: rtl,
        child: super.build(context),
      );
    }
    final theme = IconTheme.of(context);
    final ink = color ?? theme.color!;
    final opacity = theme.opacity ?? 1;
    final tint = _tint(context, opacity);
    final extent = size ?? theme.size ?? 24;
    return Semantics(
      label: semanticLabel,
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: SizedBox.square(
          dimension: theme.applyTextScaling == true
              ? MediaQuery.textScalerOf(context).scale(extent)
              : extent,
          child: _HoverClock(
            effect: effect,
            builder: (time) => CustomPaint(
              painter: IconDrawing(
                contour,
                ink.withValues(alpha: ink.a * opacity),
                time,
                tint: tint,
                mirror: rtl,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Painted symbols such as the reversible play/pause mark share this trigger.
class SymbolHover extends StatelessWidget {
  const SymbolHover({required this.child, this.forward = false, super.key});
  final Widget child;
  final bool forward;

  @override
  Widget build(BuildContext context) => _TransformIcon(
    effect: forward ? _Effect.right : _Effect.expand,
    rtl: false,
    child: child,
  );
}

class _TransformIcon extends StatelessWidget {
  const _TransformIcon({
    required this.effect,
    required this.rtl,
    required this.child,
  });
  final _Effect effect;
  final bool rtl;
  final Widget child;
  @override
  Widget build(BuildContext context) => _HoverClock(
    effect: effect,
    builder: (time) =>
        _PaintMotion(time: time, effect: effect, rtl: rtl, child: child),
  );
}

class _HoverClock extends StatefulWidget {
  const _HoverClock({required this.effect, required this.builder});
  final _Effect effect;
  final Widget Function(Animation<double>) builder;

  @override
  State<_HoverClock> createState() => _HoverClockState();
}

class _HoverClockState extends State<_HoverClock>
    with SingleTickerProviderStateMixin, HoverListener<_HoverClock> {
  final _time = ProxyAnimation(kAlwaysDismissedAnimation);
  AnimationController? _clock;
  bool _inside = false;
  bool _enabled = false;

  @override
  void didChangeDependencies() {
    final enabled =
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (_enabled && !enabled) _clock?.reset();
    // Joining an already hovered button (e.g. after Copy confirms) should
    // not replay a second entrance on top of its confirmation animation.
    super.didChangeDependencies();
    _enabled = enabled;
  }

  @override
  void didUpdateWidget(_HoverClock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.effect != oldWidget.effect) _clock?.reset();
  }

  @override
  void onHoverChanged(bool inside) {
    if (inside == _inside) return;
    _inside = inside;
    if (!_enabled) return;
    final motion = widget.effect;
    if (!inside) {
      if (!motion.once) _clock?.reverse();
      return;
    }
    final clock = _clock ??= AnimationController(
      vsync: this,
      reverseDuration: AppMotion.feedback,
    );
    if (_time.parent != clock) _time.parent = clock;
    clock.duration = motion.duration;
    if (motion.once && clock.isAnimating) return;
    clock.forward(from: motion.once ? 0 : null);
  }

  @override
  void dispose() {
    _clock?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final painted = RepaintBoundary(child: widget.builder(_time));
    if (hasHoverOwner) return painted;
    return MouseRegion(
      opaque: false,
      onEnter: (event) {
        if (event.kind != PointerDeviceKind.touch) onHoverChanged(true);
      },
      onExit: (_) => onHoverChanged(false),
      child: painted,
    );
  }
}

enum _Effect {
  parts,
  right,
  left,
  up,
  down,
  turn,
  rewind,
  expand,
  search(once: true, duration: Duration(milliseconds: 800)),
  gear(once: true, duration: Duration(milliseconds: 900)),
  moon(once: true, duration: Duration(milliseconds: 900)),
  undo(once: true, duration: AppMotion.gesture),
  rock(once: true, duration: Duration(milliseconds: 800)),
  write(once: true, duration: Duration(milliseconds: 720)),
  bounce(once: true, duration: AppMotion.gesture),
  tilt(once: true, duration: AppMotion.gesture),
  audio(once: true, duration: Duration(milliseconds: 780)),
  draw(once: true, duration: AppMotion.gesture);

  const _Effect({this.once = false, this.duration = AppMotion.icon});
  final bool once;
  final Duration duration;
}

// A single lookup for each font glyph. Stroke animations use the contour
// timeline below, including a one-shot gesture for time-based marks.
final _effects = <IconData, _Effect>{
  AppIcons.accessibility: _Effect.rock,
  AppIcons.arrowDown: _Effect.down,
  AppIcons.arrowRight: _Effect.right,
  AppIcons.arrowUp: _Effect.up,
  AppIcons.audioLines: _Effect.audio,
  AppIcons.badgeCheck: _Effect.bounce,
  AppIcons.bookOpen: _Effect.tilt,
  AppIcons.bookmarkPlus: _Effect.up,
  AppIcons.check: _Effect.draw,
  AppIcons.chevronDown: _Effect.down,
  AppIcons.chevronLeft: _Effect.left,
  AppIcons.chevronRight: _Effect.right,
  AppIcons.chevronUp: _Effect.up,
  AppIcons.circle: _Effect.expand,
  AppIcons.circleAlert: _Effect.bounce,
  AppIcons.circleCheck: _Effect.draw,
  AppIcons.circleQuestionMark: _Effect.bounce,
  AppIcons.clock: _Effect.draw,
  AppIcons.cloud: _Effect.up,
  AppIcons.cloudOff: _Effect.tilt,
  AppIcons.cornerDownRight: _Effect.right,
  AppIcons.ellipsis: _Effect.audio,
  AppIcons.fileAudio: _Effect.tilt,
  AppIcons.fileSpreadsheet: _Effect.draw,
  AppIcons.fileText: _Effect.draw,
  AppIcons.folderX: _Effect.rock,
  AppIcons.history: _Effect.turn,
  AppIcons.hourglass: _Effect.gear,
  AppIcons.info: _Effect.draw,
  AppIcons.keyRound: _Effect.tilt,
  AppIcons.keyboard: _Effect.tilt,
  AppIcons.listChecks: _Effect.draw,
  AppIcons.lock: _Effect.rock,
  AppIcons.messageSquare: _Effect.tilt,
  AppIcons.mic: _Effect.audio,
  AppIcons.micOff: _Effect.tilt,
  AppIcons.monitorDown: _Effect.down,
  AppIcons.moon: _Effect.moon,
  AppIcons.notebookText: _Effect.tilt,
  AppIcons.pencil: _Effect.write,
  AppIcons.play: _Effect.right,
  AppIcons.quote: _Effect.tilt,
  AppIcons.refreshCw: _Effect.turn,
  AppIcons.rotateCcw: _Effect.rewind,
  AppIcons.save: _Effect.down,
  AppIcons.search: _Effect.search,
  AppIcons.searchX: _Effect.search,
  AppIcons.settings: _Effect.gear,
  AppIcons.shield: _Effect.tilt,
  AppIcons.shieldCheck: _Effect.bounce,
  AppIcons.smartphone: _Effect.tilt,
  AppIcons.sparkles: _Effect.bounce,
  AppIcons.spellCheck: _Effect.draw,
  AppIcons.sun: _Effect.audio,
  AppIcons.sunMoon: _Effect.rewind,
  AppIcons.undo2: _Effect.undo,
  AppIcons.volumeX: _Effect.rock,
  AppIcons.zap: _Effect.bounce,
};

class _PaintMotion extends SingleChildRenderObjectWidget {
  const _PaintMotion({
    required this.time,
    required this.effect,
    required this.rtl,
    required super.child,
  });
  final Animation<double> time;
  final _Effect effect;
  final bool rtl;
  @override
  _PaintGlyph createRenderObject(BuildContext context) =>
      _PaintGlyph(time, effect, rtl);
  @override
  void updateRenderObject(BuildContext context, _PaintGlyph renderObject) =>
      renderObject.update(time, effect, rtl);
}

// Transform paint only. Do not transform the pointer region, text layout,
// semantics or the original button's hit test. Idle icons need no ticker.
class _PaintGlyph extends RenderProxyBox {
  _PaintGlyph(this._time, this._effect, this._rtl);
  Animation<double> _time;
  _Effect _effect;
  bool _rtl;

  void update(Animation<double> time, _Effect effect, bool rtl) {
    if (_time == time && _effect == effect && rtl == _rtl) return;
    if (attached) _listen(false);
    _time = time;
    _effect = effect;
    _rtl = rtl;
    if (attached) _listen(true);
    markNeedsPaint();
  }

  void _listen(bool listen) {
    if (listen) {
      _time.addListener(markNeedsPaint);
    } else {
      _time.removeListener(markNeedsPaint);
    }
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _listen(true);
  }

  @override
  void detach() {
    _listen(false);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final value = _time.value;
    if (value == 0 || _effect.once && value == 1) {
      super.paint(context, offset);
      return;
    }
    final center = size.center(Offset.zero);
    final matrix = Matrix4.translationValues(center.dx, center.dy, 0);
    _transform(matrix, value);
    matrix.translateByDouble(-center.dx, -center.dy, 0, 1);
    context.pushTransform(needsCompositing, offset, matrix, super.paint);
  }

  void _transform(Matrix4 matrix, double t) {
    final d = AppMotion.fade.transform(t);
    final sign = _rtl ? -1.0 : 1.0;
    final unit = math.min(size.shortestSide, 24.0) / 24;
    void move(double x, double y) =>
        matrix.translateByDouble(x * unit * sign, y * unit, 0, 1);
    void scale(double s) => matrix.scaleByDouble(s, s, 1, 1);
    switch (_effect) {
      case _Effect.left:
        move(-3 * d, 0);
      case _Effect.right:
        move(3 * d, 0);
      case _Effect.up:
        move(0, -2.5 * d);
      case _Effect.down:
        move(0, 2.5 * d);

      case _Effect.expand:
        scale(1 + .12 * d);
      case _Effect.rock:
        matrix.rotateZ(_keyframes(t, const [0, -6, 7, 0]) * math.pi / 180);
        scale(1 - .075 * math.sin(math.pi * t));
      case _Effect.tilt:
        final wave = math.sin(math.pi * d);
        matrix.rotateZ(-.22 * wave);
        scale(1 - .05 * wave);
      case _Effect.write:
        final dx = _keyframes(t, const [0, -1, .5, -1, .5, 0]);
        move(dx, -dx);
      case _Effect.bounce:
        move(0, _keyframes(t, const [0, -2, 0, -.8, 0]));
      default:
        matrix.rotateZ(_rotation(t, d));
    }
  }

  double _rotation(double t, double eased) => switch (_effect) {
    _Effect.search =>
      _keyframes(t, const [0, 17, -10, 5, -1, 0]) * math.pi / 180,
    _Effect.moon => _keyframes(t, const [0, -15, 8, -3, 0]) * math.pi / 180,
    _Effect.undo => -math.sin(math.pi * eased) * math.pi / 18,
    _Effect.gear => eased * math.pi,
    _Effect.turn => eased * math.pi / 4,
    _Effect.rewind => -eased * math.pi / 5,
    _ => 0,
  };
}

double _keyframes(double t, List<double> values) {
  final index = t * (values.length - 1);
  final i = math.min(index.floor(), values.length - 2);
  return values[i] +
      (values[i + 1] - values[i]) * AppMotion.fade.transform(index - i);
}
