import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../widgets/pill_face.dart';
import 'pill_draft_gap.dart';

const _verticalPadding = 9.0;

/// Each face reserves its own space for controls before measuring the labels.
enum PillLayout {
  compact(width: 210, controls: 76, expansion: 0),
  active(width: AppTheme.mobilePillWidth + 20, controls: 158, expansion: 1),
  error(width: 312, controls: 96, expansion: .86, minHeight: 96);

  const PillLayout({
    required this.width,
    required this.controls,
    required this.expansion,
    this.minHeight = AppTheme.mobilePillBar + 2 * _verticalPadding,
  });

  final double width;
  final double controls;
  final double expansion;
  final double minHeight;
}

/// The Android texture stays fixed. The face, ribbon and controls share this
/// single reversible tween, even if a session ends during expansion.
class PillViewport extends StatefulWidget {
  const PillViewport({
    required this.layout,
    required this.copy,
    required this.builder,
    required this.shortcut,
    required this.dismissError,
    super.key,
  });

  final PillLayout layout;
  final ValueChanged<String> shortcut;
  final VoidCallback dismissError;
  final ({List<TextSpan> labels, String draft, int? draftGap}) copy;
  final Widget Function(double expansion, double contentHeight) builder;

  @override
  State<PillViewport> createState() => _PillViewportState();
}

class _PillViewportState extends State<PillViewport> {
  static const _window = MethodChannel('app/dictation/pillWindow');
  static const _horizontalPadding = 10.0;
  final _contentKey = GlobalKey();
  Alignment? _anchor;
  (int, int, bool)? _reported;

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
    if (call.method == 'outside') {
      if (widget.layout == PillLayout.error) widget.dismissError();
      return;
    }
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
    return PillDraftGap(
      draft: widget.copy.labels.isEmpty ? widget.copy.draft : '',
      take: widget.copy.draftGap,
      builder: (text, opacity) => _viewport(alignment, text, opacity),
    );
  }

  Widget _viewport(
    Alignment alignment,
    String text,
    Animation<double> opacity,
  ) => LayoutBuilder(
    builder: (context, bounds) {
      final size = bounds.biggest;
      final target = _measureBase(context, size);
      final draft = _draft(
        context,
        text,
        target.width,
        size.height - target.height,
      );
      final preview = draft == null
          ? null
          : FadeTransition(opacity: opacity, child: draft);
      final goal = (
        width: target.width,
        height: target.height + (draft?.extent ?? 0),
        bar: math.max(0.0, target.height - 2 * _verticalPadding),
        expansion: widget.layout.expansion,
      );
      return Align(
        alignment: alignment,
        child: MediaQuery.disableAnimationsOf(context)
            ? _frame(context, goal, size, preview)
            : TweenAnimationBuilder<_PillFrame>(
                tween: _PillFrameTween(goal),
                curve: AppMotion.travel,
                duration: goal.expansion == 0
                    ? AppMotion.feedback
                    : AppMotion.swap,
                builder: (context, frame, _) =>
                    _frame(context, frame, size, preview),
              ),
      );
    },
  );

  Size _measureBase(BuildContext context, Size bounds) {
    final scaler = MediaQuery.textScalerOf(context);
    final layout = widget.layout;
    final extraWidth = layout == PillLayout.error
        ? 2 * math.max(0.0, scaler.scale(14) - 14)
        : 0.0;
    final maxWidth = math.min(bounds.width, PillLayout.active.width);
    var width = math.min(layout.width + extraWidth, maxWidth);
    var height = layout.minHeight;
    final labels = widget.copy.labels;
    if (labels.isNotEmpty) {
      final horizontal = 2 * _horizontalPadding + layout.controls;
      final painter = TextPainter(
        textDirection: Directionality.of(context),
        textScaler: scaler,
      );
      if (layout == PillLayout.compact) {
        for (final label in labels) {
          painter.text = label;
          painter.layout(maxWidth: math.max(0.0, maxWidth - horizontal));
          width = math.max(width, painter.width.ceilToDouble() + horizontal);
        }
        width = math.min(width, maxWidth);
      }
      var textHeight = 0.0;
      for (final (index, label) in labels.indexed) {
        painter.maxLines = index == 1 ? 1 : null;
        painter.text = label;
        painter.layout(maxWidth: math.max(0.0, width - horizontal));
        textHeight += painter.height;
      }
      painter.dispose();
      height = math.max(layout.minHeight, textHeight.ceilToDouble() + 26);
    }
    return Size(width, math.min(bounds.height, height));
  }

  PillDraft? _draft(
    BuildContext context,
    String text,
    double width,
    double available,
  ) {
    if (text.isEmpty) return null;
    return PillDraft.measure(
      context,
      text,
      width - 2 * _horizontalPadding,
      available,
    );
  }

  Widget _frame(
    BuildContext context,
    _PillFrame frame,
    Size bounds,
    Widget? draft,
  ) {
    final width = math.min(bounds.width, frame.width);
    final height = math.min(bounds.height, frame.height);
    final contentHeight = math.max(0.0, height - 2 * _verticalPadding);
    _syncTouchArea(width, height, MediaQuery.devicePixelRatioOf(context));
    return SizedBox(
      key: _contentKey,
      width: width,
      height: height,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: _horizontalPadding,
          vertical: _verticalPadding,
        ),
        child: PillFace(
          child: Material(
            type: MaterialType.transparency,
            child: IconButtonTheme(
              data: AppButtons.pillIcons,
              child: _body(frame, contentHeight, draft),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(_PillFrame frame, double height, Widget? draft) {
    // At stop the draft is cleared immediately. Keep its shrinking space
    // above the controls until the face has finished collapsing.
    final bar = math.min(height, frame.bar);
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          height: bar,
          child: widget.builder(frame.expansion, bar),
        ),
        if (draft != null && height > bar)
          Positioned(left: 0, right: 0, top: 0, bottom: bar, child: draft),
      ],
    );
  }

  // Only report a changed pixel footprint. No updates for audio meter frames.
  void _syncTouchArea(double width, double height, double scale) {
    final pixels = (
      (width * scale).round(),
      (height * scale).round(),
      widget.layout == PillLayout.error,
    );
    if (_reported == pixels) return;
    _reported = pixels;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || pixels != _reported) return;
      unawaited(
        _window.invokeMethod<void>('size', [pixels.$1, pixels.$2, pixels.$3]),
      );
    });
  }
}

typedef _PillFrame = ({
  double width,
  double height,
  double bar,
  double expansion,
});

class _PillFrameTween extends Tween<_PillFrame> {
  _PillFrameTween(_PillFrame target) : super(end: target);

  @override
  _PillFrame lerp(double t) => (
    width: lerpDouble(begin!.width, end!.width, t)!,
    height: lerpDouble(begin!.height, end!.height, t)!,
    bar: lerpDouble(begin!.bar, end!.bar, t)!,
    expansion: lerpDouble(begin!.expansion, end!.expansion, t)!,
  );
}
