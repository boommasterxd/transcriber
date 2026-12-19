import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import 'hover_group.dart';

typedef KeyboardAction = ({
  String label,
  VoidCallback? onActivate,
  BorderRadius focusBorderRadius,
  bool? selected,
  bool inMutuallyExclusiveGroup,
});

enum _Content { label, row, toggle }

/// Adds keyboard activation, semantics and a visible focus indicator to a hit
/// target.
class KeyboardActionTarget extends StatefulWidget {
  const KeyboardActionTarget({
    super.key,
    required this.child,
    required this.action,
    this.liveRegion = false,
    this.pressedScale = 1,
    this.hoverInset = EdgeInsets.zero,
  }) : _content = _Content.label;

  // A row retains its visible text, status and any toggle semantics. A single
  // detector owns the whole row so a transparent ink reaction cannot repaint
  // the list underneath the shared pointer highlight.
  const KeyboardActionTarget.row({
    super.key,
    required this.child,
    required BorderRadius radius,
    required VoidCallback? onTap,
    bool toggle = false,
  }) : _content = toggle ? _Content.toggle : _Content.row,
       action = (
         label: '',
         onActivate: onTap,
         focusBorderRadius: radius,
         selected: null,
         inMutuallyExclusiveGroup: false,
       ),
       liveRegion = false,
       pressedScale = .99,
       hoverInset = EdgeInsets.zero;

  final _Content _content;

  final Widget child;
  final KeyboardAction action;
  final bool liveRegion;
  final double pressedScale;
  final EdgeInsets hoverInset;

  @override
  State<KeyboardActionTarget> createState() => _KeyboardActionTargetState();
}

/// Draws the shared keyboard focus ring around a native row control.
class RowFocusOutline extends StatefulWidget {
  const RowFocusOutline({
    super.key,
    required this.radius,
    required this.child,
    this.enabled = true,
  });

  final BorderRadius radius;
  final Widget child;
  final bool enabled;

  @override
  State<RowFocusOutline> createState() => _RowFocusOutlineState();
}

class _RowFocusOutlineState extends State<RowFocusOutline> {
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addHighlightModeListener(_highlightModeChanged);
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_highlightModeChanged);
    super.dispose();
  }

  void _highlightModeChanged(FocusHighlightMode _) {
    if (_focused) setState(() {});
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    includeSemantics: false,
    onFocusChange: (focused) => setState(() => _focused = focused),
    child: CustomPaint(
      foregroundPainter:
          _focused &&
              FocusManager.instance.highlightMode ==
                  FocusHighlightMode.traditional
          ? _FocusOutline(
              radius: widget.radius,
              colors: context.palette.focusIndicatorColors,
            )
          : null,
      child: HoverTarget(
        radius: widget.radius,
        enabled: widget.enabled,
        child: widget.child,
      ),
    ),
  );
}

class _KeyboardActionTargetState extends State<KeyboardActionTarget>
    with SingleTickerProviderStateMixin {
  // Allocate the ticker only on the first press. The wrapper keeps its
  // geometry, focus ring and hit area still while the contents respond.
  final _progress = ProxyAnimation(kAlwaysDismissedAnimation);
  AnimationController? _press;
  bool _held = false;
  bool _reduced = false;
  bool get _responds => _enabled && !_reduced && widget.pressedScale != 1;

  void _down() {
    if (!_responds) return;
    _held = true;
    final press = _press ??= AnimationController(
      vsync: this,
      duration: AppMotion.press,
      reverseDuration: AppMotion.feedback,
    )..addStatusListener(_finishTap);
    _progress.parent = press;
    press.forward();
  }

  void _finishTap(AnimationStatus status) {
    if (!_held && status == AnimationStatus.completed) _press?.reverse();
  }

  void _up() {
    _held = false;
    if (_press?.isCompleted == true) _press?.reverse();
  }

  void _cancel() {
    _held = false;
    _press?.reverse();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    if (_reduced) _press?.reset();
  }

  @override
  void didUpdateWidget(KeyboardActionTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_responds) {
      _held = false;
      _press?.reset();
    }
  }

  @override
  void dispose() {
    _press?.dispose();
    super.dispose();
  }

  bool _showFocusHighlight = false;
  bool get _enabled => widget.action.onActivate != null;

  void _setFocusHighlight(bool value) {
    if (_showFocusHighlight != value) {
      setState(() => _showFocusHighlight = value);
    }
  }

  @override
  Widget build(BuildContext context) => FocusableActionDetector(
    enabled: _enabled,
    mouseCursor: _enabled ? SystemMouseCursors.click : MouseCursor.defer,
    onShowFocusHighlight: _setFocusHighlight,
    shortcuts: const <ShortcutActivator, Intent>{
      SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
      SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
    },
    actions: <Type, Action<Intent>>{
      ActivateIntent: CallbackAction<ActivateIntent>(
        onInvoke: (_) {
          _down();
          _up();
          widget.action.onActivate?.call();
          return null;
        },
      ),
    },
    child: HoverTarget(
      radius: widget.action.focusBorderRadius,
      enabled: _enabled,
      inset: widget.hoverInset,
      child: _semantics(context),
    ),
  );

  Widget _semantics(BuildContext context) {
    if (widget._content != _Content.label) {
      return Semantics(
        enabled: _enabled,
        button: widget._content == _Content.row ? true : null,
        child: _gesture(context),
      );
    }
    return Semantics(
      container: true,
      button: !widget.action.inMutuallyExclusiveGroup,
      enabled: _enabled,
      liveRegion: widget.liveRegion,
      label: widget.action.label,
      selected: widget.action.inMutuallyExclusiveGroup
          ? null
          : widget.action.selected,
      checked: widget.action.inMutuallyExclusiveGroup
          ? widget.action.selected
          : null,
      inMutuallyExclusiveGroup: widget.action.inMutuallyExclusiveGroup,
      onTap: widget.action.onActivate,
      child: ExcludeSemantics(child: _gesture(context)),
    );
  }

  Widget _gesture(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: widget.action.onActivate,
    onTapDown: _responds ? (_) => _down() : null,
    onTapUp: _responds ? (_) => _up() : null,
    onTapCancel: _responds ? _cancel : null,
    child: CustomPaint(
      foregroundPainter: _enabled && _showFocusHighlight
          ? _FocusOutline(
              radius: widget.action.focusBorderRadius,
              inset: isDesktop ? EdgeInsets.zero : widget.hoverInset,
              colors: context.palette.focusIndicatorColors,
            )
          : null,
      child: widget.pressedScale == 1
          ? widget.child
          : ScaleTransition(
              scale: _progress
                  .drive(CurveTween(curve: AppMotion.fade))
                  .drive(Tween(begin: 1.0, end: widget.pressedScale)),
              child: widget.child,
            ),
    ),
  );
}

class _FocusOutline extends CustomPainter {
  const _FocusOutline({
    required this.radius,
    required this.colors,
    this.inset = EdgeInsets.zero,
  });

  final BorderRadius radius;
  final List<Color> colors;
  final EdgeInsets inset;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = AppPalette.focusWidth;
    final bounds = radius
        .toRRect(inset.deflateRect(Offset.zero & size))
        .scaleRadii();
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    for (var index = 0; index < colors.length; index++) {
      final offset = (index + 0.5) * stroke;
      paint.color = colors[index];
      canvas.drawRRect(bounds.deflate(offset), paint);
    }
  }

  @override
  bool shouldRepaint(_FocusOutline oldDelegate) =>
      radius != oldDelegate.radius ||
      inset != oldDelegate.inset ||
      !listEquals(colors, oldDelegate.colors);
}
