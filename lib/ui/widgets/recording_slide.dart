import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/platform.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';

/// One pointer owns the slide. Measure the live target, including safe insets
/// and the tablet sidebar, rather than assuming a screen edge.
class RecordingSlide extends ValueNotifier<double> {
  RecordingSlide({this.pauseOnRight = false}) : super(0);

  final bool pauseOnRight;
  final target = GlobalKey();

  bool reach(Offset position) {
    final box = target.currentContext?.findRenderObject() as RenderBox?;
    if (value == 1 || box == null || !box.hasSize) return false;
    final center = box.localToGlobal(box.size.center(Offset.zero));
    final distance = (position - center).distance;
    value = (1 - (distance - 33) / 95).clamp(0, 1);
    if (value < 1) return false;
    HapticFeedback.mediumImpact();
    return true;
  }
}

class HoldRecordingRow extends StatelessWidget {
  const HoldRecordingRow({
    required this.strings,
    this.transcribe = false,
    required this.slide,
    super.key,
  });

  final AppStrings strings;
  final bool transcribe;
  final RecordingSlide slide;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final hint = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      textDirection: slide.pauseOnRight ? TextDirection.rtl : TextDirection.ltr,
      children: [
        Icon(
          slide.pauseOnRight ? AppIcons.chevronRight : AppIcons.chevronLeft,
          color: colors.action,
        ),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              transcribe ? strings.recReleaseTranscribe : strings.recRelease,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(color: colors.accentDeep),
            ),
          ),
        ),
      ],
    );
    return Row(
      textDirection: slide.pauseOnRight ? TextDirection.rtl : TextDirection.ltr,
      children: [
        SlidePauseTarget(slide: slide, label: strings.recPause),
        const SizedBox(width: 6),
        Expanded(
          child: Container(
            constraints: BoxConstraints(minHeight: AppTheme.actionHeight),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            decoration: BoxDecoration(
              color: colors.accentSoft,
              borderRadius: BorderRadius.circular(AppTheme.radiusPill),
            ),
            child: hint,
          ),
        ),
      ],
    );
  }
}

class SlidePauseTarget extends StatelessWidget {
  const SlidePauseTarget({
    required this.slide,
    required this.label,
    this.size,
    super.key,
  });

  final RecordingSlide slide;
  final String label;
  final double? size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    key: slide.target,
    dimension: size ?? AppTheme.actionHeight,
    child: Semantics(
      label: label,
      child: ValueListenableBuilder<double>(
        valueListenable: slide,
        builder: (context, amount, _) => _pauseTarget(context, amount),
      ),
    ),
  );

  Widget _pauseTarget(BuildContext context, double amount) {
    final colors = context.palette;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: amount),
      duration: AppTheme.motion(context, AppMotion.press),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) {
        final fill = Color.lerp(colors.accentSoft, colors.action, t)!;
        // Interpolating opposite foregrounds would hide the pause bars midway.
        final bars = fill.computeLuminance() > .179
            ? Colors.black
            : Colors.white;
        return Transform.scale(
          scale: reduced ? 1 : 1 + .14 * t,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: fill,
              border: Border.all(
                color: colors.action.withValues(alpha: .25 + .75 * t),
                width: 1 + 2 * t,
              ),
            ),
            child: Icon(AppIcons.pause, size: isDesktop ? 21 : 31, color: bars),
          ),
        );
      },
    );
  }
}
