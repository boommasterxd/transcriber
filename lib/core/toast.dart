import 'package:material_ui/material_ui.dart';

/// App-wide messenger key so any layer can show a toast/snackbar without a
/// local BuildContext, for example confirmations from nested screens.
final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

/// Floating notices keep their native swipe, undo and timeout behavior.
extension NoticeMotion on ScaffoldMessengerState {
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showNotice(
    SnackBar notice,
  ) => showSnackBar(
    _NoticeFrame(notice),
    snackBarAnimationStyle: MediaQuery.maybeDisableAnimationsOf(context) == true
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: Duration(milliseconds: 220),
            reverseDuration: Duration(milliseconds: 160),
          ),
  );
}

// Keep Material's queue, live region, dismiss gesture and actions. Its default
// height reveal slices the corners off a floating pill during the first frames.
class _NoticeFrame extends SnackBar {
  _NoticeFrame(this.notice, {super.key, super.animation})
    : super(
        content: notice.content,
        action: notice.action,
        persist: notice.persist,
        duration: notice.duration,
        behavior: notice.behavior,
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
    if (MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context)) {
      return bar;
    }
    final eased = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    return FadeTransition(
      opacity: eased,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, .13),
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
