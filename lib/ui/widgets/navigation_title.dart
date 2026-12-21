import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import 'transcript_title.dart';

/// Titles share the navigation row. Full text remains available to screen
/// readers and on long press even on a narrow phone with large system type.
class NavigationTitle extends StatelessWidget {
  const NavigationTitle(this.title, {super.key, this.middleEllipsis = false});

  final String title;
  final bool middleEllipsis;
  static const lineHeight = 1.14;

  static double fontSize(double width) {
    if (isDesktop) return width < 220 ? 16 : 18;
    return width < 220 ? 19 : 24;
  }

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Tooltip(
      message: title,
      excludeFromSemantics: true,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final style = Theme.of(context).textTheme.titleLarge?.copyWith(
            fontSize: fontSize(bounds.maxWidth),
            height: lineHeight,
            letterSpacing: -0.5,
            fontWeight: FontWeight.w700,
          );
          if (middleEllipsis) return TranscriptTitle(title, style: style);
          return Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          );
        },
      ),
    ),
  );
}
