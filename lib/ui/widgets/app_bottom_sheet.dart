import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import 'app_scaffold.dart';
import 'bottom_sheet_drag.dart';
import 'motion_transition.dart';

Future<T?> showAppBottomSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool useSafeArea = false,
  double maxWidth = AppTheme.readingWidth,
}) => showModalBottomSheet<T>(
  context: context,
  sheetAnimationStyle: AppTheme.overlayMotion(context, sheet: true),
  useRootNavigator: true,
  isScrollControlled: true,
  enableDrag: false,
  useSafeArea: useSafeArea,
  showDragHandle: false,
  backgroundColor: Colors.transparent,
  barrierColor: Colors.black.withValues(alpha: 0.45),
  constraints: MediaQuery.sizeOf(context).width >= AppTheme.tabletMinWidth
      ? BoxConstraints(maxWidth: maxWidth)
      : null,
  builder: (context) =>
      BottomSheetDrag(child: RepaintBoundary(child: builder(context))),
);

class AppBottomSheetFrame extends StatelessWidget {
  const AppBottomSheetFrame({
    super.key,
    required this.child,
    this.expand = false,
    this.contentHeight,
    this.contentPadding = EdgeInsets.zero,
  }) : assert(!expand || contentHeight == null);

  final Widget child;
  final bool expand;

  /// A stable viewport, clamped to the available space above the safe area.
  final double? contentHeight;
  final EdgeInsetsGeometry contentPadding;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final body = Column(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 4),
          child: Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: MediaQuery.highContrastOf(context)
                  ? palette.muted
                  : palette.ink.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(AppTheme.radiusPill),
            ),
          ),
        ),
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
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.92,
      ),
      decoration: BoxDecoration(
        gradient: accentLight(context),
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppTheme.radiusSheet),
        ),
      ),
      child: SafeArea(
        top: false,
        child: expand
            ? SizedBox.expand(child: body)
            : contentHeight != null
            ? body
            : MotionSize(child: body),
      ),
    );
  }
}
