import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Bridge a withdrawn live draft only while its take and editor are current.
class PillDraftGap extends StatefulWidget {
  const PillDraftGap({
    super.key,
    required this.draft,
    required this.take,
    required this.builder,
  });

  final String draft;
  final int? take;
  final Widget Function(String draft, Animation<double> opacity) builder;

  @override
  State<PillDraftGap> createState() => _PillDraftGapState();
}

class _PillDraftGapState extends State<PillDraftGap>
    with SingleTickerProviderStateMixin {
  // Match the hold and smoothstep fade in desktop/pill_preview.h and
  // desktop/pill_motion.h.
  static const _hold = Duration(milliseconds: 400);
  static const _curve = Cubic(1 / 3, 0, 2 / 3, 1);
  late final _opacity = AnimationController(vsync: this, value: 1)
    ..addStatusListener(_finishFade);
  bool _reduced = false;
  String _held = '';
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    if (_reduced) _reset();
  }

  @override
  void didUpdateWidget(PillDraftGap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_reduced || widget.take == null || widget.take != oldWidget.take) {
      _reset();
    } else if (widget.draft.isNotEmpty) {
      if (_held.isNotEmpty) {
        _cancelHold();
        _held = '';
        _opacity.animateTo(1, duration: AppMotion.swap, curve: _curve);
      } else if (oldWidget.draft.isEmpty) {
        _opacity.value = 1;
      }
    } else if (oldWidget.draft.isNotEmpty) {
      _held = oldWidget.draft;
      _timer = Timer(_hold, _fade);
    }
  }

  void _fade() {
    _timer = null;
    _opacity.animateBack(0, duration: AppMotion.swap, curve: _curve);
  }

  void _finishFade(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && _held.isNotEmpty) {
      setState(() => _held = '');
    }
  }

  void _cancelHold() {
    _timer?.cancel();
    _timer = null;
  }

  void _reset() {
    _cancelHold();
    _held = '';
    _opacity.value = 1;
  }

  @override
  void dispose() {
    _cancelHold();
    _opacity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(widget.draft.isEmpty ? _held : widget.draft, _opacity);
}
