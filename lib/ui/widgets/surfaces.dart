import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';

/// One self-contained result, preview or status. Ordinary rows stay flat.
class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.padding,
    this.highlighted = false,
    this.clip = false,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final bool highlighted;
  final bool clip;

  /// Slivers use the same surface without wrapping lazy content in a box.
  static BoxDecoration decoration(
    BuildContext context, {
    bool highlighted = false,
  }) => context.palette.cardSurface(highlighted: highlighted);

  @override
  Widget build(BuildContext context) => Container(
    padding: padding ?? EdgeInsets.all(AppTheme.cardInset),
    clipBehavior: clip ? Clip.antiAlias : Clip.none,
    decoration: decoration(context, highlighted: highlighted),
    child: child,
  );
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
