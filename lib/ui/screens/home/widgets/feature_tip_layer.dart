import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';

/// The rear edges and the revealed card share the same position and tint.
class FeatureTipLayer extends StatelessWidget {
  const FeatureTipLayer({
    super.key,
    required this.inset,
    required this.depth,
    this.child,
  });

  static const step = 3.5;
  final EdgeInsets inset;
  final double depth;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tint = Color.lerp(
      palette.accentSoft,
      palette.action,
      depth > 1 ? .13 : .32,
    );
    return Padding(
      padding: inset,
      child: Transform.translate(
        offset: Offset(0, -step * depth),
        child: Transform.scale(
          alignment: Alignment.topCenter,
          scale: 1 - .04 * depth,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: tint,
              borderRadius: BorderRadius.circular(AppTheme.radiusCard),
            ),
            child: child == null
                ? null
                : Opacity(opacity: 1 - depth, child: child),
          ),
        ),
      ),
    );
  }
}
