import 'package:material_ui/material_ui.dart';

import '../core/theme/app_palette.dart';
import '../core/theme/app_theme.dart';

/// A shared fade and slide-up transition for in-app navigation.
Route<T> fadeSlideRoute<T>(BuildContext context, Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: AppTheme.motion(context, 300),
    reverseTransitionDuration: AppTheme.motion(context, 225),
    pageBuilder: (_, animation, _) => _FadeSlideTransition(animation, page),
  );
}

class _FadeSlideTransition extends StatelessWidget {
  _FadeSlideTransition(Animation<double> animation, this.child)
    : _opacity = animation.drive(_pageOpacity),
      _position = animation.drive(_pagePosition),
      _cover = animation.drive(_coverOpacity);

  // Fade a flat color over the cut so the incoming page needs no alpha layer.
  static const _cut = .36;
  static final _pageOpacity = CurveTween(curve: const Threshold(_cut));
  static final _pagePosition =
      Tween<Offset>(begin: const Offset(0, .016), end: Offset.zero).chain(
        CurveTween(curve: const Interval(_cut, 1, curve: Curves.easeOutCubic)),
      );
  static final _coverOpacity = TweenSequence<double>([
    TweenSequenceItem(
      weight: _cut,
      tween: CurveTween(curve: Curves.easeInOut),
    ),
    TweenSequenceItem(
      weight: 1 - _cut,
      tween: Tween(
        begin: 1.0,
        end: 0.0,
      ).chain(CurveTween(curve: Curves.easeOutCubic)),
    ),
  ]);

  final Widget child;
  final Animation<double> _opacity;
  final Animation<Offset> _position;
  final Animation<double> _cover;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final canvas = reduced ? Colors.transparent : context.palette.bg;
    // Keep the page mounted when the platform preference changes mid-route.
    return Stack(
      fit: StackFit.expand,
      children: [
        ValueListenableBuilder<double>(
          valueListenable: reduced ? kAlwaysCompleteAnimation : _opacity,
          builder: (_, opacity, child) =>
              IgnorePointer(ignoring: opacity == 0, child: child),
          child: FadeTransition(
            opacity: reduced ? kAlwaysCompleteAnimation : _opacity,
            child: ColoredBox(
              color: canvas,
              child: SlideTransition(
                position: reduced
                    ? const AlwaysStoppedAnimation(Offset.zero)
                    : _position,
                child: RepaintBoundary(child: child),
              ),
            ),
          ),
        ),
        IgnorePointer(
          child: FadeTransition(
            opacity: reduced ? kAlwaysDismissedAnimation : _cover,
            child: ColoredBox(color: canvas),
          ),
        ),
      ],
    );
  }
}
