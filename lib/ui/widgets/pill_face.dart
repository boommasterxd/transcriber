import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/hover_icon.dart';
import 'voice_ribbon.dart';

/// The settings illustration and the floating overlay use the same face.
class PillFace extends StatelessWidget {
  const PillFace({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      DecoratedBox(decoration: context.palette.pillSurface, child: child);
}

/// The primary button stays at the same end as the pill grows. The two
/// secondary controls fade into the space released by the expanding ribbon.
class PillMicrophone extends StatelessWidget {
  const PillMicrophone({
    this.expansion = 0,
    this.waveform = const VoiceRibbon(height: 33),
    this.symbol = const MotionIcon(AppIcons.mic, size: 23),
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
    final diameter = isDesktop ? AppTheme.desktopControl : 40 + 4 * expansion;
    final target = isDesktop ? AppTheme.desktopPillHeight : 48.0;
    final inset = isDesktop ? 0.0 : 4.0;
    return Stack(
      alignment: Alignment.center,
      children: [
        PositionedDirectional(
          start: 14 + 40 * expansion,
          end: 62 + 42 * expansion,
          child: waveform,
        ),
        if (discard != null)
          PositionedDirectional(start: inset, child: _reveal(discard!)),
        if (pause != null)
          PositionedDirectional(end: target + 4, child: _reveal(pause!)),
        PositionedDirectional(
          end: inset,
          child: SizedBox.square(
            dimension: target,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: diameter,
                  height: diameter,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: p.controlFill,
                  ),
                ),
                IconTheme(
                  data: IconThemeData(color: p.onControlFill),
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
