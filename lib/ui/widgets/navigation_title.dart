import 'package:material_ui/material_ui.dart';

/// Titles share the navigation row. Full text remains available to screen
/// readers and on long press even on a narrow phone with large system type.
class NavigationTitle extends StatelessWidget {
  const NavigationTitle(this.title, {super.key, this.singleLine = false});

  final String title;
  final bool singleLine;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Tooltip(
      message: title,
      excludeFromSemantics: true,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final narrow = bounds.maxWidth < 220;
          final size = narrow ? 19.0 : 24.0;
          return Text(
            title,
            maxLines: singleLine ? 1 : 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontSize: size,
              height: 1.14,
              letterSpacing: -0.5,
              fontWeight: FontWeight.w700,
            ),
          );
        },
      ),
    ),
  );
}
