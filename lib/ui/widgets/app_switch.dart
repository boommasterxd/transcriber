import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Retain Flutter's focus, activation and gesture handling while using the
/// same bounded travel as the selection thumb. The parent owns the value.
class AppSwitch extends StatefulWidget {
  const AppSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.inTile = false,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool inTile;

  @override
  State<AppSwitch> createState() => _AppSwitchState();
}

class _AppSwitchState extends State<AppSwitch>
    with TickerProviderStateMixin, ToggleableStateMixin {
  bool _dragging = false;
  bool _reduced = false;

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
    if (_reduced && !_dragging) _settle();
  }

  @override
  void didUpdateWidget(AppSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (value != oldWidget.value || (_dragging && !isInteractive)) {
      _dragging = false;
      _settle();
    }
  }

  void _settle() {
    final target = value ? 1.0 : 0.0;
    if (_reduced) {
      positionController.value = target;
    } else {
      positionController.duration = const Duration(milliseconds: 245);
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
        child: buildToggleable(
          size: Size(60, widget.inTile ? 40 : kMinInteractiveDimension),
          mouseCursor: WidgetStatePropertyAll(
            isInteractive ? SystemMouseCursors.click : SystemMouseCursors.basic,
          ),
          painter: _SwitchPainter(
            positionController,
            Theme.of(context).colorScheme,
            Directionality.of(context),
            states,
            downPosition != null,
          ),
        ),
      ),
    ),
  );
}

class _SwitchPainter extends CustomPainter {
  _SwitchPainter(
    this.progress,
    this.colors,
    this.direction,
    this.states,
    this.pressed,
  ) : super(repaint: progress);

  static const travel = 20.0;
  final Animation<double> progress;
  final ColorScheme colors;
  final TextDirection direction;
  final Set<WidgetState> states;
  final bool pressed;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    final disabled = states.contains(WidgetState.disabled);
    final center = size.center(Offset.zero);
    final track = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: 52, height: 32),
      const Radius.circular(16),
    );
    final brush = Paint();
    final fill = Color.lerp(
      colors.surfaceContainerHighest,
      disabled ? colors.onSurface : colors.primary,
      t,
    )!;
    final edge = disabled
        ? colors.onSurface.withValues(alpha: .12)
        : colors.outline;
    canvas.drawRRect(
      track,
      brush..color = disabled ? fill.withValues(alpha: .12) : fill,
    );
    canvas.drawRRect(
      track.deflate(1),
      brush
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Color.lerp(edge, edge.withValues(alpha: 0), t)!,
    );
    if (states.contains(WidgetState.focused)) {
      canvas.drawRRect(track.inflate(3), brush..color = colors.primary);
    }
    final x = (direction == TextDirection.ltr ? t : 1 - t) - .5;
    final thumb = center.translate(x * travel, 0);
    brush.style = PaintingStyle.fill;
    if (pressed || states.contains(WidgetState.hovered)) {
      canvas.drawCircle(
        thumb,
        20,
        brush..color = colors.primary.withValues(alpha: .12),
      );
    }
    final off = disabled
        ? colors.onSurface.withValues(alpha: .38)
        : colors.outline;
    final on = disabled ? colors.surface : colors.onPrimary;
    final radius = 8 + 4 * t;
    // Keep the thumb edge visible while its fill crosses the track color.
    if (!disabled && t > 0 && t < 1) {
      final rim = colors.onSurface;
      canvas.drawCircle(
        thumb,
        radius + 1,
        brush..color = rim.withValues(alpha: 3 * t * (1 - t)),
      );
    }
    canvas.drawCircle(thumb, radius, brush..color = Color.lerp(off, on, t)!);
  }

  @override
  bool shouldRepaint(_SwitchPainter old) =>
      old.progress != progress ||
      old.colors != colors ||
      old.direction != direction ||
      old.pressed != pressed ||
      !setEquals(old.states, states);
}

class AppSwitchTile extends StatelessWidget {
  const AppSwitchTile({
    super.key,
    required this.title,
    this.subtitle,
    this.contentPadding,
    required this.value,
    required this.onChanged,
  });
  final Widget title;
  final Widget? subtitle;
  final EdgeInsetsGeometry? contentPadding;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: ListTile(
      internalAddSemanticForOnTap: false,
      title: title,
      subtitle: subtitle,
      contentPadding: contentPadding,
      enabled: onChanged != null,
      onTap: onChanged == null ? null : () => onChanged!(!value),
      trailing: ExcludeFocus(
        child: AppSwitch(value: value, onChanged: onChanged, inTile: true),
      ),
    ),
  );
}
