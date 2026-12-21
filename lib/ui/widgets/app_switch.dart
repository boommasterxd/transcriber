import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/hover_intent.dart';
import 'keyboard_action_target.dart';
import 'preference_layout.dart';

/// Retain Flutter's focus, activation and gesture handling while using the
/// same bounded travel as the selection thumb. The parent owns the value.
class AppSwitch extends StatefulWidget {
  const AppSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.inTile = false,
  });

  static double get targetWidth => isDesktop ? 44 : 60;

  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool inTile;

  @override
  State<AppSwitch> createState() => _AppSwitchState();
}

class _AppSwitchState extends State<AppSwitch>
    with
        TickerProviderStateMixin,
        ToggleableStateMixin,
        HoverListener<AppSwitch> {
  bool _dragging = false;
  bool _reduced = false;
  bool _inside = false;
  late final _hover = AnimationController(
    vsync: this,
    duration: AppMotion.hover,
  );

  @override
  bool get value => widget.value;
  @override
  bool get tristate => false;
  @override
  ValueChanged<bool?>? get onChanged =>
      widget.onChanged == null ? null : (next) => widget.onChanged?.call(next!);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    onHoverChanged(_inside);
    if (_reduced && !_dragging) _settle();
  }

  @override
  void didUpdateWidget(AppSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (isInteractive != (oldWidget.onChanged != null)) onHoverChanged(_inside);
    if (value != oldWidget.value || (_dragging && !isInteractive)) {
      _dragging = false;
      _settle();
    }
  }

  @override
  void dispose() {
    _hover.dispose();
    super.dispose();
  }

  // Keep mouse feedback independent of the last touch or keyboard event.
  @override
  void onHoverChanged(bool inside) {
    _inside = inside;
    final target = inside && isInteractive ? 1.0 : 0.0;
    if (_reduced || !isInteractive) {
      _hover.value = target;
    } else {
      _hover.animateTo(target, curve: AppMotion.fade);
    }
  }

  void _settle() {
    final target = value ? 1.0 : 0.0;
    if (_reduced) {
      positionController.value = target;
    } else {
      positionController.duration = AppMotion.selection;
      positionController.animateTo(target, curve: AppMotion.travel);
    }
  }

  void _drag(DragUpdateDetails details) {
    if (!_dragging) return;
    final sign = Directionality.of(context) == TextDirection.ltr ? 1 : -1;
    positionController.value += sign * details.delta.dx / _SwitchPainter.travel;
  }

  void _finish({bool cancelled = false}) {
    if (!_dragging) return;
    _dragging = false;
    final next = positionController.value >= .5;
    _settle();
    if (!cancelled && next != value) widget.onChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    toggled: value,
    child: Listener(
      // A platform cancellation can otherwise end an accepted horizontal drag.
      onPointerCancel: (_) => _finish(cancelled: true),
      child: GestureDetector(
        excludeFromSemantics: true,
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragStart: !isInteractive
            ? null
            : (_) {
                _dragging = true;
                positionController.stop();
              },
        onHorizontalDragUpdate: isInteractive ? _drag : null,
        onHorizontalDragEnd: isInteractive ? (_) => _finish() : null,
        onHorizontalDragCancel: isInteractive
            ? () => _finish(cancelled: true)
            : null,
        child: MouseRegion(
          onEnter: hasHoverOwner ? null : (_) => onHoverChanged(true),
          onExit: hasHoverOwner ? null : (_) => onHoverChanged(false),
          child: buildToggleable(
            size: Size(
              AppSwitch.targetWidth,
              widget.inTile && !isDesktop ? 40 : AppTheme.controlExtent,
            ),
            mouseCursor: WidgetStatePropertyAll(
              isInteractive
                  ? SystemMouseCursors.click
                  : SystemMouseCursors.basic,
            ),
            painter: _SwitchPainter(
              positionController,
              _hover,
              context.palette,
              Directionality.of(context),
              states,
              downPosition != null,
            ),
          ),
        ),
      ),
    ),
  );
}

class _SwitchPainter extends CustomPainter {
  _SwitchPainter(
    this.progress,
    this.hoverFade,
    this.colors,
    this.direction,
    this.states,
    this.pressed,
  ) : super(repaint: Listenable.merge([progress, hoverFade]));

  static double get travel => isDesktop ? 14 : 20;
  final Animation<double> progress;
  final Animation<double> hoverFade;
  final AppPalette colors;
  final TextDirection direction;
  final Set<WidgetState> states;
  final bool pressed;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    final disabled = states.contains(WidgetState.disabled);
    final center = size.center(Offset.zero);
    final height = isDesktop ? 22.0 : 32.0;
    final outline = colors.controlOutline;
    final track = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: height + travel, height: height),
      Radius.circular(height / 2),
    );
    final brush = Paint();
    final hover = hoverFade.value;
    if (hover > 0) {
      canvas.drawRRect(
        track.inflate(3),
        brush..color = Color.lerp(null, colors.switchHover, hover)!,
      );
    }
    final style = colors.switchColors(disabled);
    canvas.drawRRect(
      track,
      brush..color = Color.lerp(style.offTrack, style.onTrack, t)!,
    );
    canvas.drawRRect(
      track.deflate(outline.width / 2),
      brush
        ..style = PaintingStyle.stroke
        ..strokeWidth = outline.width
        ..color = outline.color.withValues(alpha: outline.color.a * (1 - t)),
    );
    if (states.contains(WidgetState.focused)) {
      canvas.drawRRect(
        track.inflate(3),
        brush
          ..strokeWidth = colors.keyboardFocus.width
          ..color = colors.keyboardFocus.color,
      );
    }
    final x = (direction == TextDirection.ltr ? t : 1 - t) - .5;
    final thumb = center.translate(x * travel, 0);
    brush.style = PaintingStyle.fill;
    if (pressed) {
      canvas.drawCircle(
        thumb,
        isDesktop ? 14 : 20,
        brush..color = colors.switchPress,
      );
    }
    final radius = (isDesktop ? 6 + 2 * t : 8 + 4 * t) + hover;
    final stretch = hover * (isDesktop ? 2 : 3);
    final knob = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: thumb.translate(-x * stretch, 0),
        width: radius * 2 + stretch,
        height: radius * 2,
      ),
      Radius.circular(radius),
    );
    // Keep the thumb edge visible while its fill crosses the track color.
    if (!disabled && t > 0 && t < 1) {
      final rim = colors.ink;
      canvas.drawRRect(
        knob.inflate(1),
        brush..color = rim.withValues(alpha: 3 * t * (1 - t)),
      );
    }
    canvas.drawRRect(
      knob,
      brush..color = Color.lerp(style.offKnob, style.onKnob, t)!,
    );
  }

  @override
  bool shouldRepaint(_SwitchPainter old) =>
      old.progress != progress ||
      old.hoverFade != hoverFade ||
      old.colors != colors ||
      old.direction != direction ||
      old.pressed != pressed ||
      !setEquals(old.states, states);
}

class AppSwitchTile extends StatelessWidget {
  const AppSwitchTile({
    super.key,
    required this.title,
    this.leading,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });
  final Widget title;
  final Widget? leading;
  final Widget? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: KeyboardActionTarget.row(
      radius: PreferenceLayout.radius,
      toggle: true,
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: ListTile(
        leading: leading,
        internalAddSemanticForOnTap: false,
        title: title,
        subtitle: PreferenceLayout.caption(subtitle),
        enabled: onChanged != null,
        trailing: ExcludeFocus(
          child: RepaintBoundary(
            child: AppSwitch(value: value, onChanged: onChanged, inTile: true),
          ),
        ),
      ),
    ),
  );
}
