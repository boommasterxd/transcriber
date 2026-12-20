import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/hover_icon.dart';
import '../../core/utils/formatting.dart';
import 'voice_ribbon.dart';

/// The settings illustration and the floating overlay use the same face.
class PillFace extends StatelessWidget {
  const PillFace({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      DecoratedBox(decoration: context.palette.pillSurface, child: child);
}

/// Wrap at the final width even during expansion. Clip from the top so
/// the newest line and the controls below it keep the same baseline.
class PillDraft extends StatelessWidget {
  const PillDraft._(this.text, this.width, this.extent, this.inset);

  final TextSpan text;
  final double width;
  final double extent;
  final double inset;
  static const _side = 19.0;

  static PillDraft? measure(
    BuildContext context,
    String draft,
    double faceWidth,
    double available,
  ) {
    final width = faceWidth - 2 * _side;
    if (width <= 0 || available < 1) return null;
    final span = TextSpan(
      text: draft,
      style: Theme.of(context).textTheme.bodyLarge
          ?.copyWith(color: context.palette.ink, height: 1.32),
    );
    final painter = TextPainter(
      text: span,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: width);
    final lines = painter.computeLineMetrics();
    painter.dispose();
    var height = 0.0;
    for (final line in lines.reversed.take(5)) {
      if (height + line.height + 8 > available) break;
      height += line.height;
    }
    if (height == 0) return null;
    final inset = math.min(14.0, available - height);
    return PillDraft._(span, width, height + inset, inset);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: inset, left: _side, right: _side),
    child: ClipRect(
      child: OverflowBox(
        alignment: Alignment.bottomLeft,
        minWidth: width,
        maxWidth: width,
        minHeight: 0,
        maxHeight: double.infinity,
        child: RichText(
          text: text,
          textScaler: MediaQuery.textScalerOf(context),
        ),
      ),
    ),
  );
}

/// Keep the meter usable on small keyboards and with larger system fonts.
class PillMeter extends StatelessWidget {
  const PillMeter({required this.wave, required this.elapsed, super.key});

  final Widget wave;
  final Duration elapsed;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final font = MediaQuery.textScalerOf(context).scale(14);
      if (bounds.maxWidth < 58 + 4 * font || font > 32) return wave;
      return Row(
        textDirection: TextDirection.ltr,
        children: [
          Expanded(child: wave),
          const SizedBox(width: 10),
          Text(
            formatDuration(elapsed.inSeconds).padLeft(5, '0'),
            textDirection: TextDirection.ltr,
            maxLines: 1,
            style: AppTheme.mono(
              color: context.palette.ink,
              size: 14,
              weight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 10),
        ],
      );
    },
  );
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
