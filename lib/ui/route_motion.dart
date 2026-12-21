import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/app_palette.dart';
import '../core/theme/app_theme.dart';
import 'widgets/motion_transition.dart';
import 'widgets/resizable_sidebar.dart';

/// A shared fade and slide-up transition for in-app navigation.
Route<T> fadeSlideRoute<T>(
  BuildContext context,
  Widget page, {
  RouteSettings? settings,
  bool readerPane = false,
}) {
  return PageRouteBuilder<T>(
    settings: settings,
    opaque: !readerPane,
    transitionDuration: AppTheme.motion(context, AppMotion.page),
    reverseTransitionDuration: AppTheme.motion(context, AppMotion.pageExit),
    pageBuilder: (context, animation, _) {
      final transition = _FadeSlideTransition(animation, page);
      if (!readerPane) return transition;
      return Consumer(
        builder: (context, ref, _) => LayoutBuilder(
          builder: (context, bounds) {
            final safe = MediaQuery.paddingOf(context);
            final width = bounds.maxWidth;
            final split = width >= AppTheme.tabletMinWidth;
            return ReaderPane(
              split: split,
              child: Padding(
                padding: EdgeInsets.only(
                  left: split
                      ? safe.left +
                            Sidebar.library.resolve(
                              context,
                              ref,
                              width - safe.horizontal,
                            ) +
                            1
                      : 0,
                ),
                child: transition,
              ),
            );
          },
        ),
      );
    },
  );
}

/// Use the actual navigation surface even in a constrained host window.
class ReaderPane extends InheritedWidget {
  const ReaderPane({super.key, required this.split, required super.child});

  final bool split;

  static bool isSplit(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ReaderPane>()?.split ?? false;

  @override
  bool updateShouldNotify(ReaderPane oldWidget) => oldWidget.split != split;
}

class _FadeSlideTransition extends StatelessWidget {
  _FadeSlideTransition(Animation<double> animation, this.child)
    : _backdrop = animation.drive(
        CurveTween(curve: const Interval(0, .66, curve: AppMotion.fade)),
      ),
      _opacity = animation.drive(
        CurveTween(curve: const Interval(.22, 1, curve: AppMotion.fade)),
      ),
      _position = animation.drive(_pagePosition);

  static final _pagePosition = Tween<Offset>(
    begin: const Offset(0, .01),
    end: Offset.zero,
  ).chain(CurveTween(curve: AppMotion.travel));

  final Widget child;
  final Animation<double> _backdrop;
  final Animation<double> _opacity;
  final Animation<Offset> _position;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    // Dim outgoing text ahead of the incoming page. The two fades overlap
    // without a hard cut or two fully legible titles in the same position.
    return MotionInteractionGate(
      opacity: reduced ? kAlwaysCompleteAnimation : _opacity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          FadeTransition(
            opacity: reduced ? kAlwaysCompleteAnimation : _backdrop,
            child: ColoredBox(color: context.palette.bg),
          ),
          FadeTransition(
            opacity: reduced ? kAlwaysCompleteAnimation : _opacity,
            child: SlideTransition(
              position: reduced
                  ? const AlwaysStoppedAnimation(Offset.zero)
                  : _position,
              child: RepaintBoundary(child: child),
            ),
          ),
        ],
      ),
    );
  }
}
