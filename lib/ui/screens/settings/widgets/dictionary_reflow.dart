import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// A term can change sliver rows, losing its element. Track only mounted
/// children, in viewport coordinates, across a change to the actual word list.
class DictionaryReflow {
  DictionaryReflow(this.clock);
  final Animation<double> clock;
  final _mounted = <_TermBox>{};
  Map<String, Offset> _previous = {};
  bool get hasPrevious => _previous.isNotEmpty;
  static const slideEnd = .52;

  void capture() {
    _previous = {
      for (final box in _mounted)
        if (box.hasSize) box.word: box.position + box.shift,
    };
  }

  void clear() => _previous = {};

  Widget place(String word, Widget child) =>
      _TermPosition(key: ValueKey(word), flow: this, word: word, child: child);
}

class _TermPosition extends SingleChildRenderObjectWidget {
  const _TermPosition({
    required super.key,
    required this.flow,
    required this.word,
    required super.child,
  });
  final DictionaryReflow flow;
  final String word;

  @override
  _TermBox createRenderObject(BuildContext context) => _TermBox(flow, word);

  @override
  void updateRenderObject(BuildContext context, _TermBox renderObject) {
    renderObject.markNeedsPaint();
  }
}

class _TermBox extends RenderProxyBox {
  _TermBox(this.flow, this.word);

  final DictionaryReflow flow;
  final String word;
  Offset shift = Offset.zero;
  Offset _start = Offset.zero;
  bool _wrapped = false;
  Map<String, Offset>? _snapshot;

  Offset get position => localToGlobal(
    Offset.zero,
    ancestor: RenderAbstractViewport.maybeOf(this),
  );

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    flow._mounted.add(this);
    flow.clock.addListener(_tick);
  }

  @override
  void detach() {
    flow.clock.removeListener(_tick);
    flow._mounted.remove(this);
    super.detach();
  }

  void _tick() {
    if (shift != Offset.zero || flow._previous.containsKey(word)) {
      markNeedsPaint();
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!identical(_snapshot, flow._previous)) {
      _snapshot = flow._previous;
      final old = flow._previous[word];
      _start = old == null ? Offset.zero : old - position;
      // Keep intact rows visible as they slide vertically. Only stagger
      // terms that would otherwise cross other labels diagonally.
      _wrapped = _start.dy.abs() > 1 && _start.dx.abs() > 1;
      if (_wrapped) _start = Offset(0, _start.dy.sign * 6);
    }
    // Let neighbours clear the destination before a wrapped label appears.
    final t = flow.clock.value;
    const split = DictionaryReflow.slideEnd;
    final phase = _wrapped ? (t - split) / (1 - split) : t / split;
    final progress = AppMotion.travel.transform(phase.clamp(0.0, 1.0));
    shift = _start * (1 - progress);
    if (_wrapped && progress < 1) {
      if (progress > 0) {
        context.pushOpacity(
          offset + shift,
          (255 * progress).round(),
          super.paint,
        );
      }
      return;
    }
    super.paint(context, offset + shift);
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.translateByDouble(shift.dx, shift.dy, 0, 1);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      !(_wrapped && flow.clock.value < DictionaryReflow.slideEnd) &&
      result.addWithPaintOffset(
        offset: shift,
        position: position,
        hitTest: (result, point) =>
            super.hitTestChildren(result, position: point),
      );
}
