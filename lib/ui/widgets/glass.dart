import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';

/// The dock sits above the library's edge fade.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.radius = AppTheme.radiusPill,
    this.floating = false,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final double radius;
  final bool floating;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: context.palette.glassSurface(
      radius: radius,
      floating: floating,
    ),
    child: Padding(padding: padding, child: child),
  );
}
