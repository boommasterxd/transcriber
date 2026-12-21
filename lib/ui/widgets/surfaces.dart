import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';

/// One task, result or preview. Group related rows on the same surface.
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

  /// Decorate the entire group without eagerly building the rows.
  static Widget sliver(
    BuildContext context, {
    required List<Widget> slivers,
    EdgeInsetsGeometry? padding,
  }) => DecoratedSliver(
    decoration: decoration(context),
    sliver: SliverPadding(
      padding: padding ?? EdgeInsets.all(AppTheme.cardInset),
      sliver: SliverMainAxisGroup(slivers: slivers),
    ),
  );

  static BoxDecoration decoration(
    BuildContext context, {
    bool highlighted = false,
  }) => context.palette.cardSurface(highlighted: highlighted);

  @override
  Widget build(BuildContext context) {
    // Keep borders out of layout, including at zero expansion height.
    final style = decoration(context, highlighted: highlighted);
    final content = Padding(
      padding: padding ?? EdgeInsets.all(AppTheme.cardInset),
      child: child,
    );
    return DecoratedBox(
      decoration: style,
      child: clip
          ? ClipRRect(borderRadius: style.borderRadius!, child: content)
          : content,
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
