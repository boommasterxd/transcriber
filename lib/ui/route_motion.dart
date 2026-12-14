import 'package:material_ui/material_ui.dart';

import '../core/theme/app_palette.dart';
import '../core/theme/app_theme.dart';

/// A shared fade and slide-up transition for in-app navigation.
Route<T> fadeSlideRoute<T>(BuildContext context, Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: AppTheme.motion(context, 315),
    reverseTransitionDuration: AppTheme.motion(context, 260),
    pageBuilder: (_, animation, _) => _FadeSlideTransition(animation, page),
  );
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
  late final _interactive = _opacity.drive(
    CurveTween(curve: const Threshold(.5)),
  );

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    // Dim outgoing text ahead of the incoming page. The two fades overlap
    // without a hard cut or two fully legible titles in the same position.
    return ValueListenableBuilder<double>(
      valueListenable: reduced ? kAlwaysCompleteAnimation : _interactive,
      builder: (_, interactive, child) => ExcludeSemantics(
        excluding: interactive == 0,
        child: IgnorePointer(ignoring: interactive == 0, child: child),
      ),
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
