import 'package:material_ui/material_ui.dart';

import 'theme/app_theme.dart';

/// App-wide messenger key so any layer can show a toast/snackbar without a
/// local BuildContext, for example confirmations from nested screens.
final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

/// Floating notices keep their native swipe, undo and timeout behavior.
extension NoticeMotion on ScaffoldMessengerState {
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showNotice(
    SnackBar notice,
  ) {
    final media = MediaQuery.maybeOf(context);
    final reduced =
        media?.disableAnimations == true || media?.accessibleNavigation == true;
    return showSnackBar(
      _NoticeFrame(notice, key: notice.key),
      snackBarAnimationStyle: reduced
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: Duration(milliseconds: 245),
              reverseDuration: Duration(milliseconds: 185),
            ),
    );
  }
}

// Keep Material's queue, live region, dismiss gesture and actions. Its default
// height reveal slices the corners off a floating pill during the first frames.
class _NoticeFrame extends SnackBar {
  _NoticeFrame(this.notice, {super.key, super.animation})
    : super(
        content: notice.content,
        action: notice.action,
        persist: notice.persist,
        showCloseIcon: notice.showCloseIcon,
        duration: notice.duration,
        behavior: notice.behavior,
        width: notice.width,
      );

  final SnackBar notice;

  @override
  SnackBar withAnimation(Animation<double> newAnimation, {Key? fallbackKey}) =>
      _NoticeFrame(notice, key: key ?? fallbackKey, animation: newAnimation);

  @override
  State<SnackBar> createState() => _NoticeFrameState();
}

class _NoticeFrameState extends State<_NoticeFrame> {
  @override
  Widget build(BuildContext context) {
    final animation = widget.animation!;
    final bar = widget.notice.withAnimation(
      animation.drive(ConstantTween<double>(1)),
    );
    final reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final eased = animation.drive(CurveTween(curve: AppMotion.travel));
    return FadeTransition(
      opacity: reduced ? kAlwaysCompleteAnimation : eased,
      child: SlideTransition(
        position: reduced
            ? const AlwaysStoppedAnimation(Offset.zero)
            : Tween<Offset>(
                begin: const Offset(0, .08),
                end: Offset.zero,
              ).animate(eased),
        child: bar,
      ),
    );
  }
}

/// Shows a short floating toast. No-op if the messenger isn't mounted.
void showAppToast(
  String message, {
  bool isError = false,
  ScaffoldMessengerState? messenger,
}) {
  final target = messenger ?? scaffoldMessengerKey.currentState;
  if (target == null) return;
  target.hideCurrentSnackBar();
  target.showNotice(
    SnackBar(
      content: isError
          ? Builder(
              builder: (context) => Row(
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    size: 20,
                    color: DefaultTextStyle.of(context).style.color,
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(message)),
                ],
              ),
            )
          : Text(message),
      duration: Duration(seconds: isError ? 4 : 2),
      behavior: SnackBarBehavior.floating,
    ),
  );
}
