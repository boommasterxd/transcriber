import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_theme.dart';
import '../../widgets/motion_transition.dart';
import '../../widgets/resizable_sidebar.dart';
import 'widgets/record_sheet.dart';

/// One reversible timeline for the reader, the held preview and its route.
/// The library itself stays mounted, including its scroll position.
class RecordPaneScope extends InheritedWidget {
  const RecordPaneScope({
    required this.progress,
    required super.child,
    super.key,
  });

  final ProxyAnimation progress;

  @override
  bool updateShouldNotify(RecordPaneScope oldWidget) =>
      progress != oldWidget.progress;
}

/// Sample the source once. The library and recorder share the same dock frame.
class RecordOrigin {
  const RecordOrigin(this.dock, this.button, this.pane);
  final Rect dock;
  final Rect button;
  final ProxyAnimation? pane;
  bool get split => pane != null;

  Duration duration(BuildContext context) =>
      AppTheme.motion(context, split ? AppMotion.page : AppMotion.sheet);

  // The controls settle just before the rest of the sheet.
  Animation<double> controlsProgress(Animation<double> progress) => split
      ? progress
      : progress.drive(CurveTween(curve: const Interval(0, .82)));

  factory RecordOrigin.from(BuildContext button, BuildContext? dock) {
    final overlay = Overlay.of(button).context.findRenderObject();
    Rect bounds(BuildContext target) {
      final box = target.findRenderObject()! as RenderBox;
      return box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
    }

    return RecordOrigin(
      bounds(dock ?? button),
      bounds(button),
      MediaQuery.widthOf(button) >= AppTheme.tabletMinWidth
          ? button.getInheritedWidgetOfExactType<RecordPaneScope>()?.progress
          : null,
    );
  }
}

/// Leave the actual library visible behind the modal route on tablets. Only
/// the reader changes pages. Controls keep the library's safe-area anchor.
class RecordTransition extends ConsumerWidget {
  const RecordTransition({
    required this.animation,
    required this.origin,
    required this.header,
    required this.body,
    required this.controls,
    super.key,
  });

  final Animation<double> animation;
  final RecordOrigin origin;
  final Widget header;
  final Widget body;
  final Widget controls;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final size = MediaQuery.sizeOf(context);
    final safe = MediaQuery.paddingOf(context);
    final progress = MediaQuery.disableAnimationsOf(context)
        ? kAlwaysCompleteAnimation
        : animation;
    final split = origin.split && size.width >= AppTheme.tabletMinWidth;
    final dock = Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.dockInset,
        8,
        AppTheme.dockInset,
        AppTheme.dockInset,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: AppTheme.dockWidth),
        child: _DockTransition(
          origin.controlsProgress(progress),
          origin,
          controls,
        ),
      ),
    );
    if (split) {
      final width = Sidebar.library.resolve(
        context,
        ref,
        size.width - safe.horizontal,
      );
      final enter = progress.drive(
        CurveTween(curve: const Interval(.1, 1, curve: AppMotion.fade)),
      );
      return Material(
        type: MaterialType.transparency,
        child: Stack(
          children: [
            Positioned.fill(
              left: safe.left + width + 1,
              child: MotionInteractionGate(
                opacity: enter,
                child: FadeTransition(
                  opacity: enter,
                  child: SlideTransition(
                    position: enter.drive(
                      Tween(begin: const Offset(0, .01), end: Offset.zero),
                    ),
                    child: RepaintBoundary(
                      child: SafeArea(
                        left: false,
                        child: Column(
                          children: [
                            header,
                            Expanded(child: body),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: safe.left,
              width: width,
              bottom: safe.bottom,
              child: Center(child: dock),
            ),
          ],
        ),
      );
    }
    return RecordSheet(
      progress: progress,
      start: origin.button,
      header: header,
      body: body,
      dock: dock,
    );
  }
}

/// Only paint the changing silhouette. No moving overlay, second microphone
/// glyph or per-frame layout of the control row.
class _DockTransition extends StatelessWidget {
  const _DockTransition(this.progress, this.origin, this.child);
  final Animation<double> progress;
  final RecordOrigin origin;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final opacity = progress.drive(
      CurveTween(curve: const Interval(.04, .70, curve: AppMotion.fade)),
    );
    return RepaintBoundary(
      child: CustomPaint(
        painter: _DockPaint(progress, origin, palette),
        child: MotionInteractionGate(
          opacity: opacity,
          child: FadeTransition(opacity: opacity, child: child),
        ),
      ),
    );
  }
}

class _DockPaint extends CustomPainter {
  _DockPaint(this.progress, this.origin, this.palette)
    : super(repaint: progress);

  final Animation<double> progress;
  final RecordOrigin origin;
  final AppPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final value = progress.value;
    if (value >= .66) return;
    final rect = Offset.zero & size;
    final radius = Radius.circular(size.height / 2);
    // Let the real library labels fade away underneath the incoming ones.
    final alpha = origin.split ? const Interval(0, .18).transform(value) : 1.0;
    final brush = Paint()..color = palette.surface.withValues(alpha: alpha);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, radius), brush);
    final source = origin.button.shift(-origin.dock.topLeft);
    final button = Rect.lerp(
      source,
      rect.deflate(6),
      const Interval(0, .66, curve: AppMotion.travel).transform(value),
    )!;
    brush.color = palette.action.withValues(alpha: alpha);
    canvas.drawRRect(RRect.fromRectAndRadius(button, radius), brush);
  }

  @override
  bool shouldRepaint(_DockPaint old) =>
      old.progress != progress ||
      old.origin != origin ||
      old.palette != palette;
}
