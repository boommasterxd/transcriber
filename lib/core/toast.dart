import 'package:material_ui/material_ui.dart';

import 'fade_edges.dart';
import 'platform.dart';
import 'theme/app_palette.dart';
import 'theme/app_theme.dart';
import 'theme/app_icons.dart';
import 'theme/hover_icon.dart';

final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

enum NoticeKind { info, error, update, removed, noteDeleted, microphone }

extension on NoticeKind {
  bool get isUndo =>
      this == NoticeKind.removed || this == NoticeKind.noteDeleted;
}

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
        // Closing an undo notice can finalize a deletion.
        persist: kind.isUndo,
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
class _SideSwipe extends StatefulWidget {
  const _SideSwipe({required this.child});

  final Widget child;

  @override
  State<_SideSwipe> createState() => _SideSwipeState();
}

class _SideSwipeState extends State<_SideSwipe> {
  final _contentKey = GlobalKey();

  void _dismiss() =>
      ScaffoldMessenger.of(context)
          .removeCurrentSnackBar(reason: SnackBarClosedReason.swipe);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      // Cap the travel distance on wide desktop and tablet layouts.
      final threshold = (104 / bounds.maxWidth).clamp(0.0, 0.3);
      final child = KeyedSubtree(key: _contentKey, child: widget.child);
      if (MediaQuery.disableAnimationsOf(context) ||
          MediaQuery.accessibleNavigationOf(context)) {
        return _DirectSideSwipe(
          width: bounds.maxWidth,
          threshold: bounds.maxWidth * threshold,
          onDismissed: _dismiss,
          child: child,
        );
      }
      return Dismissible(
        key: const ValueKey('notice-horizontal'),
        direction: DismissDirection.horizontal,
        resizeDuration: null,
        dismissThresholds: {
          DismissDirection.startToEnd: threshold,
          DismissDirection.endToStart: threshold,
        },
        onDismissed: (_) => _dismiss(),
        child: child,
      );
    },
  );
}

/// A reduced-motion swipe tracks the gesture without coasting after release.
class _DirectSideSwipe extends StatefulWidget {
  const _DirectSideSwipe({
    required this.width,
    required this.threshold,
    required this.onDismissed,
    required this.child,
  });

  final double width;
  final double threshold;
  final VoidCallback onDismissed;
  final Widget child;

  @override
  State<_DirectSideSwipe> createState() => _DirectSideSwipeState();
}

class _DirectSideSwipeState extends State<_DirectSideSwipe> {
  // Match Flutter Dismissible's horizontal fling threshold.
  static const _flingVelocity = 700.0;
  double _offset = 0;

  void _reset() => setState(() => _offset = 0);

  void _finish(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final dismiss = velocity.abs() >= _flingVelocity && _offset != 0
        ? velocity.sign == _offset.sign
        : _offset.abs() > widget.threshold;
    _reset();
    if (dismiss) widget.onDismissed();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onHorizontalDragUpdate: (details) => setState(() {
      _offset = (_offset + details.delta.dx).clamp(-widget.width, widget.width);
    }),
    onHorizontalDragEnd: _finish,
    onHorizontalDragCancel: _reset,
    child: Transform.translate(offset: Offset(_offset, 0), child: widget.child),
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
    final undo = kind.isUndo;
    final buttons = [
      if (action != null)
        if (undo)
          IconButton(
            tooltip: action.label,
            style: p.undoAction,
            icon: const MotionIcon(AppIcons.undo2),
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
          icon: MotionIcon(AppIcons.x, color: p.muted, size: 20),
          onPressed: () =>
              ScaffoldMessenger.of(context)
                  .hideCurrentSnackBar(reason: SnackBarClosedReason.dismiss),
        ),
    ];
    final gap = buttons.length > 1 ? AppTheme.toolbarGap : 0.0;
    return FadingScrollView(
      color: SnackBarTheme.of(context).backgroundColor,
      padding: EdgeInsets.fromLTRB(14, 6, close ? 4 : 12, 6),
      child: LayoutBuilder(
        builder: (context, bounds) {
          final em = MediaQuery.textScalerOf(context).scale(15);
          final minimum = undo
              ? 48 * buttons.length + 52 + em * 5
              : em * (close ? 21 : 18);
          if (buttons.isNotEmpty && bounds.maxWidth < minimum + gap) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                text,
                OverflowBar(
                  alignment: MainAxisAlignment.end,
                  spacing: gap,
                  overflowSpacing: gap,
                  children: buttons,
                ),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: text),
              if (buttons.isNotEmpty) Row(spacing: gap, children: buttons),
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
            child: MotionIcon(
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
