import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';

/// Keep large headings legible on narrow panes without constraining body text.
class ScreenTitle extends StatelessWidget {
  const ScreenTitle(this.title, {super.key, this.large = false});
  final String title;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final preferred = large ? type.headlineLarge : type.headlineMedium;
    final scaled = MediaQuery.textScalerOf(context).scale(preferred!.fontSize!);
    return Semantics(
      header: true,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final style = bounds.maxWidth < scaled * 6.2
              ? type.titleLarge
              : preferred;
          return Text(title, style: style);
        },
      ),
    );
  }
}

/// A quiet group for related controls, with no elevation over the canvas.
class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.padding,
    this.radius,
    this.clip = false,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double? radius;
  final bool clip;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: padding,
      clipBehavior: clip ? Clip.antiAlias : Clip.none,
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(radius ?? AppTheme.radiusCard),
      ),
      child: child,
    );
  }
}

/// A section heading in the same reading order as its contents.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.padding, this.headingLevel});
  final int? headingLevel;

  final String text;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding:
          padding ??
          (isDesktop
              ? const EdgeInsets.fromLTRB(2, 16, 2, 8)
              : const EdgeInsets.fromLTRB(4, 24, 4, 10)),
      child: Semantics(
        container: true,
        header: true,
        headingLevel: headingLevel,
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      ),
    );
  }
}
