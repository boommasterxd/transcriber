import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import 'voice_ribbon.dart';

/// The settings illustration and the floating overlay use the same face.
class PillFace extends StatelessWidget {
  const PillFace({required this.child, super.key});
  final Widget child;

  static Color baseColor(BuildContext context) =>
      context.palette.isDark ? const Color(0xff19191c) : context.palette.bg;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final base = baseColor(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              p.accent.withValues(alpha: p.isDark ? .16 : .09),
              base,
            ),
            base,
            Color.alphaBlend(p.accent.withValues(alpha: .035), base),
          ],
        ),
        border: Border.all(
          color: p.isDark ? Colors.white.withValues(alpha: .22) : p.line,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .12),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: .08),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// The primary button stays at the same end as the pill grows. The two
/// secondary controls fade into the space released by the expanding ribbon.
class PillMicrophone extends StatelessWidget {
  const PillMicrophone({
    this.expansion = 0,
    this.waveform = const VoiceRibbon(height: 33),
    this.symbol = const Icon(AppIcons.mic, size: 23),
    this.discard,
    this.pause,
    super.key,
  });

  final double expansion;
  final Widget waveform;
  final Widget symbol;
  final Widget? discard;
  final Widget? pause;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final diameter = 40 + 4 * expansion;
    return Stack(
      alignment: Alignment.center,
      children: [
        PositionedDirectional(
          start: 14 + 40 * expansion,
          end: 62 + 42 * expansion,
          child: waveform,
        ),
        if (discard != null)
          PositionedDirectional(start: 4, child: _reveal(discard!)),
        if (pause != null)
          PositionedDirectional(end: 52, child: _reveal(pause!)),
        PositionedDirectional(
          end: 4,
          child: SizedBox.square(
            dimension: 48,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: diameter,
                  height: diameter,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: p.action,
                  ),
                ),
                IconTheme(
                  data: IconThemeData(color: p.onAction),
                  child: symbol,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _reveal(Widget child) {
    final opacity = const Interval(
      .42,
      .94,
      curve: AppMotion.fade,
    ).transform(expansion);
    return IgnorePointer(
      ignoring: opacity < .5,
      child: ExcludeSemantics(
        excluding: opacity < .5,
        child: Opacity(opacity: opacity, child: child),
      ),
    );
  }
}
