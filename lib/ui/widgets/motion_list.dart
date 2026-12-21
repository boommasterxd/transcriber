import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'motion_transition.dart';

/// A single edit or undo moves adjacent rows. Larger result changes use one
/// fade rather than running an animation controller for every search result.
class MotionList<T> extends StatefulWidget {
  const MotionList({
    super.key,
    required this.items,
    required this.identify,
    required this.builder,
    this.growFirst = true,
    this.swipeToDelete = false,
  });

  final List<T> items;
  final Object Function(T) identify;
  final Widget Function(int) builder;
  final bool growFirst;
  final bool swipeToDelete;

  @override
  State<MotionList<T>> createState() => _MotionListState<T>();
}

class _MotionListState<T> extends State<MotionList<T>>
    with SingleTickerProviderStateMixin {
  var _list = GlobalKey<SliverAnimatedListState>();
  late final _opacity = AnimationController(
    vsync: this,
    duration: AppMotion.feedback,
    reverseDuration: AppMotion.press,
    value: 1,
  )..addStatusListener(_finishReplacement);
  MotionList<T>? _leaving;
  bool _reduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced && !_reduced && _list.currentState != null) {
      // The sliver owns its row controllers. Mount the current items to
      // dispose pending insertions and exits, keeping the outer viewport.
      _list = GlobalKey<SliverAnimatedListState>();
      _leaving = null;
      _opacity.value = 1;
    }
    _reduced = reduced;
  }

  @override
  void dispose() {
    _opacity.dispose();
    super.dispose();
  }

  // Keep the previous rows only for the fade-out. During rapid typing, swap
  // directly to the latest result at the midpoint without queuing searches.
  void _replace(MotionList<T> old) {
    if (_reduced) {
      _list = GlobalKey<SliverAnimatedListState>();
    } else if (old.items.isEmpty || _opacity.isDismissed) {
      _list = GlobalKey<SliverAnimatedListState>();
      _opacity.forward(from: 0);
    } else {
      _leaving = old;
      _opacity.reverse();
    }
  }

  void _finishReplacement(AnimationStatus status) {
    if (status != AnimationStatus.dismissed || _leaving == null) return;
    setState(() {
      _leaving = null;
      _list = GlobalKey<SliverAnimatedListState>();
    });
    _opacity.forward();
  }

  @override
  void didUpdateWidget(MotionList<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.items;
    final next = widget.items;
    final delta = next.length - old.length;
    final state = _list.currentState;
    if (state == null || _leaving != null || identical(old, next)) return;

    final id = widget.identify;
    int index = 0;
    while (index < old.length &&
        index < next.length &&
        id(old[index]) == id(next[index])) {
      index++;
    }
    if (index == old.length && delta == 0) return;
    // Grow a new section with its heading to move the rows below it.
    // When replacing an empty screen, mount the first result immediately.
    if ((old.isEmpty && !widget.growFirst) ||
        delta.abs() != 1 ||
        !_sameTail(old, next, index)) {
      if (index == old.length && index > 0) {
        // Pagination must preserve the viewport and existing row state.
        state.insertAllItems(index, delta, duration: Duration.zero);
      } else {
        _replace(oldWidget);
      }
      return;
    }

    if (delta > 0) {
      state.insertItem(
        index,
        duration: AppTheme.motion(context, AppMotion.expand),
      );
    } else {
      state.removeItem(
        index,
        (_, animation) => motionContent(
          true,
          motionListRow(
            animation,
            oldWidget.builder(index),
            hide: oldWidget.swipeToDelete,
          ),
        ),
        duration: AppTheme.motion(context, AppMotion.collapse),
      );
    }
  }

  bool _sameTail(List<T> old, List<T> next, int index) {
    final id = widget.identify;
    final shorter = old.length < next.length ? old : next;
    final longer = identical(shorter, old) ? next : old;
    for (var i = index; i < shorter.length; i++) {
      if (id(shorter[i]) != id(longer[i + 1])) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final visible = _leaving ?? widget;
    return SliverFadeTransition(
      opacity: _opacity.drive(CurveTween(curve: AppMotion.fade)),
      sliver: SliverAnimatedList(
        key: _list,
        initialItemCount: visible.items.length,
        itemBuilder: (_, index, animation) => motionContent(
          _leaving != null,
          motionListRow(animation, visible.builder(index)),
        ),
      ),
    );
  }
}

/// Shared by animated groups and the leading row of a paged history.
Widget motionListRow(
  Animation<double> animation,
  Widget child, {
  bool hide = false,
}) {
  if (animation == kAlwaysCompleteAnimation) return child;
  return SizeTransition(
    sizeFactor: animation.drive(CurveTween(curve: AppMotion.travel)),
    alignment: Alignment.topCenter,
    child: FadeTransition(
      // The finger has already moved a swiped row offscreen.
      opacity: hide
          ? kAlwaysDismissedAnimation
          : animation.drive(
              CurveTween(curve: const Interval(.24, 1, curve: AppMotion.fade)),
            ),
      child: child,
    ),
  );
}
