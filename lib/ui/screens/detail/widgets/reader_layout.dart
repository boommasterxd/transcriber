import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// Only the outer edges of a split reader carry the unused width.
typedef ReaderColumns = ({bool split, double margin});

/// Keep both independent viewports full width, even on an ultrawide display.
class ReaderLayout extends StatelessWidget {
  const ReaderLayout({
    super.key,
    required this.builder,
    this.singleColumnWidth = 744,
  });

  static const double maxWidth = AppTheme.readingWidth * 2;
  static const double _minSplitWidth = 840;

  final Widget Function(BuildContext context, ReaderColumns columns) builder;
  final double singleColumnWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final available = math.min(bounds.maxWidth, maxWidth);
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final split = available >= _minSplitWidth * math.max(1, scale);
      final width = split ? available : math.min(available, singleColumnWidth);
      return builder(context, (
        split: split,
        margin: (bounds.maxWidth - width) / 2,
      ));
    },
  );
}
