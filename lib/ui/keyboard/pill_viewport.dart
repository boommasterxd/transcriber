import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../widgets/pill_face.dart';

/// The Android texture stays fixed. The face, ribbon and controls share this
/// single reversible tween, even if a session ends during expansion.
class PillViewport extends StatefulWidget {
  const PillViewport({
    required this.expanded,
    required this.error,
    required this.builder,
    required this.shortcut,
    super.key,
  });

  final bool expanded;
  final ValueChanged<String> shortcut;
  final bool error;
  final Widget Function(double expansion) builder;

  @override
  State<PillViewport> createState() => _PillViewportState();
}

class _PillViewportState extends State<PillViewport> {
  static const _window = MethodChannel('app/dictation/pillWindow');
  static final _buttons = IconButtonThemeData(
    style: IconButton.styleFrom(
      fixedSize: const Size.square(48),
      padding: EdgeInsets.zero,
    ),
  );
  static const _compact = Size(210, 74);
  static const _active = Size(328, 74);
  static const _error = Size(312, 96);
  Alignment? _anchor;
  (int, int)? _reported;

  @override
  void initState() {
    super.initState();
    _window.setMethodCallHandler(_handleCall);
    unawaited(_restoreAnchor());
  }

  Future<void> _restoreAnchor() async {
    final initial = await _window.invokeListMethod<double>('anchor');
    if (mounted && _anchor == null && initial != null) _align(initial);
  }

  Future<void> _handleCall(MethodCall call) async {
    if (call.method == 'shortcut') {
      widget.shortcut(call.arguments as String);
      return;
    }
    if (call.method != 'anchor') throw MissingPluginException();
    _align((call.arguments as List).cast<double>());
  }

  void _align(List<double> position) {
    final next = Alignment(position.first * 2 - 1, position.last * 2 - 1);
    if (_anchor != next) setState(() => _anchor = next);
  }

  @override
  void dispose() {
    _window.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final alignment = _anchor;
    if (alignment == null) return const SizedBox.shrink();
    final target = widget.error
        ? _error
        : widget.expanded
        ? _active
        : _compact;
    return Align(
      alignment: alignment,
      child: TweenAnimationBuilder<Size?>(
        tween: SizeTween(end: target),
        curve: const Cubic(.26, .06, .2, 1),
        duration: AppTheme.motion(context, target == _compact ? 240 : 310),
        builder: (context, size, _) => _frame(context, size!),
      ),
    );
  }

  Widget _frame(BuildContext context, Size size) {
    final view = MediaQuery.sizeOf(context);
    final t = (size.width - _compact.width) / (_active.width - _compact.width);
    // Interpolate between bounded endpoints so narrow displays keep the
    // deceleration at the end of the animation.
    final start = math.min(view.width, _compact.width);
    final width = start + (math.min(view.width, _active.width) - start) * t;
    final height = math.min(view.height, size.height);
    _syncTouchArea(width, height, MediaQuery.devicePixelRatioOf(context));
    return SizedBox(
      width: width,
      height: height,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: PillFace(
          child: Material(
            type: MaterialType.transparency,
            child: IconButtonTheme(data: _buttons, child: widget.builder(t)),
          ),
        ),
      ),
    );
  }

  // Only report a changed pixel footprint. No updates for audio meter frames.
  void _syncTouchArea(double width, double height, double scale) {
    final pixels = ((width * scale).round(), (height * scale).round());
    if (_reported == pixels) return;
    _reported = pixels;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || pixels != _reported) return;
      unawaited(_window.invokeMethod<void>('size', [pixels.$1, pixels.$2]));
    });
  }
}
