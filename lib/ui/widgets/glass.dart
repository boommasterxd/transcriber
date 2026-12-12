import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';

/// Only floating controls over moving content need to sample the backdrop.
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
    final blur = floating && !highContrast;
    final tint = p.isDark ? const Color(0xFF222225) : p.bg;
    final layer = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: corners,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            tint.withValues(alpha: blur ? 0.88 : 1),
            p.surface.withValues(alpha: blur ? 0.72 : 1),
          ],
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
      child: blur
          ? ClipRRect(
              borderRadius: corners,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: layer,
              ),
            )
          : layer,
    );
  }
}
