import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';

/// The dock sits above the library's edge fade. Precompose its tint against
/// the canvas so scrolling never needs a second pass over the list pixels.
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
  Widget build(BuildContext context) {
    final p = context.palette;
    final corners = BorderRadius.circular(radius);
    final highContrast = MediaQuery.highContrastOf(context);
    final tint = p.isDark ? const Color(0xFF222225) : p.bg;
    Color frost(Color color, double alpha) => floating && !highContrast
        ? Color.alphaBlend(color.withValues(alpha: alpha), p.bg)
        : color;
    final layer = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: corners,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [frost(tint, .88), frost(p.surface, .72)],
        ),
        border: Border.all(
          color: highContrast
              ? p.muted
              : p.ink.withValues(alpha: p.isDark ? 0.16 : 0.08),
          width: 1,
        ),
      ),
      child: Padding(padding: padding, child: child),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: corners,
        boxShadow: [
          BoxShadow(
            color: floating ? p.shadowLg : p.shadow,
            blurRadius: floating ? 26 : 10,
            offset: Offset(0, floating ? 7 : 2),
          ),
        ],
      ),
      child: layer,
    );
  }
}
