import 'package:material_ui/material_ui.dart';

import '../../core/fade_edges.dart';
import '../../core/platform.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import 'app_scaffold.dart';
import 'bottom_sheet_drag.dart';
import 'dialog_heading.dart';
import 'motion_transition.dart';

Future<T?> showAppBottomSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool useSafeArea = false,
  double maxWidth = AppTheme.readingWidth,
}) {
  final surface = AppModalSurface(
    child: RepaintBoundary(child: Builder(builder: builder)),
  );
  if (isDesktop) {
    return showDialog<T>(
      context: context,
      animationStyle: AppTheme.overlayMotion(context),
      builder: (context) => Dialog(
        constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: 840),
        child: surface,
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    sheetAnimationStyle: AppTheme.overlayMotion(context, sheet: true),
    useRootNavigator: true,
    isScrollControlled: true,
    enableDrag: false,
    useSafeArea: useSafeArea,
    showDragHandle: false,
    constraints: MediaQuery.sizeOf(context).width >= AppTheme.tabletMinWidth
        ? BoxConstraints(maxWidth: maxWidth)
        : null,
    builder: (_) => BottomSheetDrag(child: surface),
  );
}

class AppBottomSheetFrame extends StatelessWidget {
  const AppBottomSheetFrame({
    super.key,
    required this.child,
    this.expand = false,
    this.header,
    this.contentHeight,
    this.contentPadding = EdgeInsets.zero,
  }) : assert(!expand || contentHeight == null);

  /// Pin the heading on desktop and let it scroll with short mobile sheets.
  factory AppBottomSheetFrame.scrolling({
    required DialogHeading heading,
    required Widget child,
    double gap = 18,
    double bottom = 16,
  }) => AppBottomSheetFrame(
    header: isDesktop ? heading : null,
    child: FadingScrollView(
      padding: AppTheme.sheetContentPadding(bottom: bottom),
      child: isDesktop
          ? child
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: gap,
              children: [heading, child],
            ),
    ),
  );

  final Widget child;
  final bool expand;

  /// Pinned above the content. Use a scrolling title for short mobile sheets.
  final Widget? header;

  /// A stable viewport, clamped to the available space above the safe area.
  final double? contentHeight;
  final EdgeInsetsGeometry contentPadding;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxHeight: MediaQuery.heightOf(context) * 0.92),
    child: SafeArea(top: false, child: LayoutBuilder(builder: _layout)),
  );

  Widget _layout(BuildContext context, BoxConstraints bounds) {
    final body = Column(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      children: [
        // The drag handle lives inside the top inset, never above it.
        SizedBox(
          height: AppTheme.gutter.clamp(0, bounds.maxHeight),
          child: isDesktop
              ? null
              : Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: context.palette.sheetHandle,
                  ),
                ),
        ),
        if (header case final heading?)
          _pinnedHeading(heading, bounds.maxHeight),
        Flexible(
          fit: expand ? FlexFit.tight : FlexFit.loose,
          child: Padding(
            padding: contentPadding,
            child: contentHeight == null
                ? child
                : SizedBox(height: contentHeight, child: child),
          ),
        ),
      ],
    );
    if (expand) return SizedBox.expand(child: body);
    return contentHeight == null ? MotionSize(child: body) : body;
  }

  // Large print must leave room for the body even in a short window. Only
  // an oversized heading scrolls, independently of the primary content.
  Widget _pinnedHeading(Widget heading, double available) {
    final limit = (available - AppTheme.gutter).clamp(0.0, available) / 2;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: limit),
      child: FadingScrollView(
        primary: false,
        padding: AppTheme.modalSides,
        child: heading,
      ),
    );
  }
}
