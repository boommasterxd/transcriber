import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// Use the space assigned to the reader, after a library pane or sheet inset.
class ReaderLayout extends StatelessWidget {
  const ReaderLayout({
    super.key,
    required this.builder,
    this.singleColumnWidth = 744,
  });

  static const double maxWidth = AppTheme.readingWidth * 2;
  static const double _minSplitWidth = 840;

  final Widget Function(BuildContext context, bool split) builder;
  final double singleColumnWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final available = math.min(bounds.maxWidth, maxWidth);
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final split = available >= _minSplitWidth * math.max(1, scale);
      return Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: split ? available : math.min(available, singleColumnWidth),
          child: builder(context, split),
        ),
      );
    },
  );
}
