import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import 'dictionary_reflow.dart';

typedef TermBuilder = Widget Function(String word);

/// Keep row virtualization. A batch shares one clock, even for 200 terms.
class DictionaryMotion extends StatefulWidget {
  const DictionaryMotion({
    super.key,
    required this.words,
    required this.term,
    required this.layout,
    this.filter = '',
    this.animateInitial = false,
  });

  final List<String> words;
  final TermBuilder term;
  final Widget Function(List<String>, TermBuilder) layout;
  final String filter;
  final bool animateInitial;

  @override
  State<DictionaryMotion> createState() => _DictionaryMotionState();
}

class _DictionaryMotionState extends State<DictionaryMotion>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(vsync: this, value: 1)
    ..addStatusListener(_finish);
  late final _flow = DictionaryReflow(_clock);
  final _added = <String, int>{};
  List<String>? _outgoing;
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    if (widget.animateInitial) _start(const []);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    if (_reduced) _reset();
  }

  @override
  void didUpdateWidget(DictionaryMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filter != widget.filter || _reduced) {
      _reset();
    } else if (!listEquals(oldWidget.words, widget.words)) {
      _start(oldWidget.words);
    }
  }

  void _reset() {
    _outgoing = null;
    _flow.clear();
    _added.clear();
    _clock.value = 1;
  }

  void _start(List<String> previous) {
    _reset();
    final old = previous.toSet();
    for (final word in widget.words) {
      if (!old.contains(word)) _added[word] = _added.length;
    }
    if (_added.isEmpty && previous.length > widget.words.length) {
      _outgoing = previous;
      _clock.duration = AppMotion.feedback;
    } else {
      _flow.capture();
      _clock.duration = _added.length > 1 ? AppMotion.sheet : AppMotion.expand;
    }
    _clock.forward(from: 0);
  }

  void _finish(AnimationStatus status) {
    if (status != AnimationStatus.completed || _outgoing == null) return;
    _flow.capture();
    setState(() => _outgoing = null);
    _clock.duration = AppMotion.collapse;
    _clock.forward(from: 0);
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.words.toSet();
    return widget.layout(_outgoing ?? widget.words, (word) {
      final child = widget.term(word);
      final leaving = !current.contains(word);
      final index = _added[word];
      if (_clock.isCompleted || (!leaving && index == null)) {
        return _flow.place(word, child);
      }
      final stagger = _added.length > 1 ? (index ?? 0).clamp(0, 6) : 0;
      final delay = _flow.hasPrevious
          ? DictionaryReflow.slideEnd + stagger * .025
          : stagger * .045;
      final moving = AnimatedBuilder(
        animation: _clock,
        child: child,
        builder: (_, pill) => _transform(pill!, leaving, delay),
      );
      return _flow.place(
        word,
        leaving
            ? ExcludeSemantics(
                child: IgnorePointer(child: ExcludeFocus(child: moving)),
              )
            : moving,
      );
    });
  }

  Widget _transform(Widget pill, bool leaving, double delay) {
    final t = ((_clock.value - delay) / (1 - delay)).clamp(0.0, 1.0);
    final progress = leaving ? 1 - t : t;
    final scale = leaving
        ? 1 - .24 * Curves.easeIn.transform(t)
        : .78 + .22 * Curves.easeOutBack.transform(t);
    return Opacity(
      opacity: (progress * 1.6).clamp(0.0, 1.0),
      child: Transform.translate(
        offset: Offset(
          0,
          leaving ? -5 * t : 6 * (1 - AppMotion.enter.transform(t)),
        ),
        child: Transform.scale(scale: scale, child: pill),
      ),
    );
  }
}
