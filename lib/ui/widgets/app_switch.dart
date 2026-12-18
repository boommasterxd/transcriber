import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../core/theme/app_theme.dart';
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
    with TickerProviderStateMixin, ToggleableStateMixin {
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
    if (_reduced) {
      _updateHover(_inside);
      if (!_dragging) _settle();
    }
  }

  @override
  void didUpdateWidget(AppSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (isInteractive != (oldWidget.onChanged != null)) _updateHover(_inside);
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
  void _updateHover(bool inside) {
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
          onEnter: (_) => _updateHover(true),
          onExit: (_) => _updateHover(false),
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
              Theme.of(context).colorScheme,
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
  final ColorScheme colors;
  final TextDirection direction;
  final Set<WidgetState> states;
  final bool pressed;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    final disabled = states.contains(WidgetState.disabled);
    final center = size.center(Offset.zero);
    final height = isDesktop ? 22.0 : 32.0;
    final outline = AppTheme.toggleOutlineWidth(height);
    final track = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: height + travel, height: height),
      Radius.circular(height / 2),
    );
    final brush = Paint();
    final hover = hoverFade.value;
    if (hover > 0) {
      canvas.drawRRect(
        track.inflate(3),
        brush..color = colors.primary.withValues(alpha: .16 * hover),
      );
    }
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
      track.deflate(outline / 2),
      brush
        ..style = PaintingStyle.stroke
        ..strokeWidth = outline
        ..color = Color.lerp(edge, edge.withValues(alpha: 0), t)!,
    );
    if (states.contains(WidgetState.focused)) {
      canvas.drawRRect(
        track.inflate(3),
        brush
          ..strokeWidth = isDesktop ? 1.5 : 2
          ..color = colors.primary,
      );
    }
    final x = (direction == TextDirection.ltr ? t : 1 - t) - .5;
    final thumb = center.translate(x * travel, 0);
    brush.style = PaintingStyle.fill;
    if (pressed) {
      canvas.drawCircle(
        thumb,
        isDesktop ? 14 : 20,
        brush..color = colors.primary.withValues(alpha: .12),
      );
    }
    final off = disabled
        ? colors.onSurface.withValues(alpha: .38)
        : colors.outline;
    final on = disabled ? colors.surface : colors.onPrimary;
    final radius = (isDesktop ? 6 + 2 * t : 8 + 4 * t) + hover;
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
    child: PreferenceLayout.focus(
      ListTile(
        leading: leading,
        internalAddSemanticForOnTap: false,
        title: title,
        subtitle: PreferenceLayout.caption(subtitle),
        enabled: onChanged != null,
        onTap: onChanged == null ? null : () => onChanged!(!value),
        trailing: ExcludeFocus(
          child: AppSwitch(value: value, onChanged: onChanged, inTile: true),
        ),
      ),
    ),
  );
}
