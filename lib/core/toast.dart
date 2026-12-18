import 'package:material_ui/material_ui.dart';

import 'fade_edges.dart';
import 'platform.dart';
import 'theme/app_palette.dart';
import 'theme/app_theme.dart';
import 'theme/app_icons.dart';

final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

enum NoticeKind { info, error, update, removed, noteDeleted, microphone }

extension NoticeMotion on ScaffoldMessengerState {
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showNotice(
    SnackBar notice, {
    NoticeKind kind = NoticeKind.info,
  }) {
    final media = MediaQuery.maybeOf(context);
    final reduced =
        media?.disableAnimations == true || media?.accessibleNavigation == true;
    return showSnackBar(
      _NoticeFrame(notice, kind, key: notice.key),
      snackBarAnimationStyle: reduced
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: AppMotion.selection,
              reverseDuration: AppMotion.feedback,
            ),
    );
  }
}

// ScaffoldMessenger owns the queue, action result and lifetime across routes.
// The portal keeps the notice above the page without moving its content.
class _NoticeFrame extends SnackBar {
  _NoticeFrame(this.notice, this.kind, {super.key, super.animation})
    : super(
        content: notice.content,
        action: notice.action,
        // Flutter otherwise keeps notices with an action open indefinitely.
        persist: false,
        duration: const Duration(seconds: 5),
        behavior: SnackBarBehavior.floating,
      );

  final SnackBar notice;
  final NoticeKind kind;

  @override
  SnackBar withAnimation(Animation<double> newAnimation, {Key? fallbackKey}) =>
      _NoticeFrame(
        notice,
        kind,
        key: key ?? fallbackKey,
        animation: newAnimation,
      );

  @override
  State<SnackBar> createState() => _NoticeFrameState();
}

class _NoticeFrameState extends State<_NoticeFrame> {
  final _portal = OverlayPortalController()..show();

  @override
  Widget build(BuildContext context) => OverlayPortal(
    controller: _portal,
    overlayChildBuilder: _overlay,
    child: const SizedBox(height: 1),
  );

  Widget _overlay(BuildContext context) {
    // Keep library actions clear of the next reader's toolbar.
    if ((widget.kind == NoticeKind.noteDeleted ||
            widget.kind == NoticeKind.update) &&
        ModalRoute.of(context)?.isFirst == false) {
      return const SizedBox.shrink();
    }
    final reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final progress = reduced
        ? kAlwaysCompleteAnimation
        : widget.animation!.drive(CurveTween(curve: AppMotion.enter));
    final inset = SnackBarTheme.of(context).insetPadding;
    return Positioned.fill(
      child: Padding(
        padding: inset ?? const EdgeInsets.all(14),
        child: Align(
          alignment: Alignment.topCenter,
          child: FadeTransition(
            opacity: progress,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, -.14),
                end: Offset.zero,
              ).animate(progress),
              child: _SideSwipe(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(21),
                    boxShadow: [
                      BoxShadow(
                        color: context.palette.shadowLg,
                        blurRadius: 18,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: SnackBar(
                    animation: kAlwaysCompleteAnimation,
                    behavior: SnackBarBehavior.floating,
                    dismissDirection: DismissDirection.up,
                    margin: EdgeInsets.zero,
                    padding: EdgeInsets.zero,
                    content: _NoticeBody(widget.notice, widget.kind),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// SnackBar handles upward drags and semantic dismissal. Let Flutter
// resolve the two drag axes so a swipe never also activates an action.
class _SideSwipe extends StatelessWidget {
  const _SideSwipe({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      // Cap the travel distance on wide desktop and tablet layouts.
      final threshold = (104 / bounds.maxWidth).clamp(0.0, 0.3);
      return Dismissible(
        key: const ValueKey('notice-horizontal'),
        direction: DismissDirection.horizontal,
        resizeDuration: null,
        dismissThresholds: {
          DismissDirection.startToEnd: threshold,
          DismissDirection.endToStart: threshold,
        },
        onDismissed: (_) =>
            ScaffoldMessenger.of(context)
                .removeCurrentSnackBar(reason: SnackBarClosedReason.swipe),
        child: child,
      );
    },
  );
}

class _NoticeBody extends StatelessWidget {
  const _NoticeBody(this.notice, this.kind);

  final SnackBar notice;
  final NoticeKind kind;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final action = notice.action;
    final close = isDesktop || notice.showCloseIcon == true;
    final text = _message(p);
    final undo = kind == NoticeKind.removed || kind == NoticeKind.noteDeleted;
    final buttons = [
      if (action != null)
        if (undo)
          IconButton(
            tooltip: action.label,
            style: IconButton.styleFrom(
              foregroundColor: p.accentDeep,
              backgroundColor: p.accentSoft,
              minimumSize: const Size.square(48),
            ),
            icon: const Icon(AppIcons.undo2),
            onPressed: () {
              ScaffoldMessenger.of(context)
                  .removeCurrentSnackBar(reason: SnackBarClosedReason.action);
              action.onPressed();
            },
          )
        else
          action,
      if (close)
        IconButton(
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          icon: Icon(AppIcons.x, color: p.muted, size: 20),
          onPressed: () =>
              ScaffoldMessenger.of(context)
                  .hideCurrentSnackBar(reason: SnackBarClosedReason.dismiss),
        ),
    ];
    return FadingScrollView(
      color: SnackBarTheme.of(context).backgroundColor,
      padding: EdgeInsets.fromLTRB(14, 6, close ? 4 : 12, 6),
      child: LayoutBuilder(
        builder: (context, bounds) {
          final em = MediaQuery.textScalerOf(context).scale(15);
          final minimum = undo
              ? 48 * buttons.length + 52 + em * 5
              : em * (close ? 21 : 18);
          if (buttons.isNotEmpty && bounds.maxWidth < minimum) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                text,
                OverflowBar(
                  alignment: MainAxisAlignment.end,
                  children: buttons,
                ),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: text),
              ...buttons,
            ],
          );
        },
      ),
    );
  }

  Widget _message(AppPalette p) {
    final error = kind == NoticeKind.error;
    final icon = switch (kind) {
      NoticeKind.update => AppIcons.monitorDown,
      NoticeKind.removed || NoticeKind.noteDeleted => AppIcons.trash2,
      NoticeKind.microphone => AppIcons.micOff,
      NoticeKind.error => AppIcons.circleAlert,
      NoticeKind.info => AppIcons.info,
    };
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 6, right: 6),
      child: Row(
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: error ? p.coralSoft : p.accentSoft,
            child: Icon(
              icon,
              size: 20,
              color: error ? p.coralInk : p.accentDeep,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(child: notice.content),
        ],
      ),
    );
  }
}

void showAppToast(
  String message, {
  bool isError = false,
  ScaffoldMessengerState? messenger,
}) {
  final target = messenger ?? scaffoldMessengerKey.currentState;
  if (target == null || !target.mounted) return;
  target.hideCurrentSnackBar();
  target.showNotice(
    SnackBar(content: Text(message)),
    kind: isError ? NoticeKind.error : NoticeKind.info,
  );
}
