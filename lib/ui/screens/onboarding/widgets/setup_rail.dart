import 'package:material_ui/material_ui.dart';

import '../../../../core/fade_edges.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../widgets/hover_group.dart';
import '../../../widgets/motion_icons.dart';
import '../../../widgets/preference_layout.dart';
import '../../../widgets/selection_track.dart';
import '../../../widgets/voice_ribbon.dart';

/// Previous choices can be revisited. Later steps still require validation.
class SetupRail extends StatelessWidget {
  const SetupRail({
    super.key,
    required this.progress,
    required this.labels,
    required this.strings,
    required this.languageSwitch,
    required this.padding,
  });

  final ({int step, ValueChanged<int>? onReturn}) progress;
  final AppStrings strings;
  final List<String> labels;
  final Widget languageSwitch;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final (:step, :onReturn) = progress;
    final type = Theme.of(context).textTheme;
    return FadingScrollView(
      padding: padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(strings.appName, style: type.headlineMedium),
                  ),
                ),
                const SizedBox(width: 10),
                languageSwitch,
              ],
            ),
          ),
          const SizedBox(height: 10),
          TweenAnimationBuilder<double>(
            duration: AppTheme.motion(context, AppMotion.expand),
            curve: AppMotion.travel,
            tween: Tween(end: step * 0.1),
            builder: (_, phase, _) => VoiceRibbon(height: 104, phase: phase),
          ),
          const SizedBox(height: 20),
          HoverGroup(
            child: SelectionTrack(
              value: step,
              child: Column(
                children: [
                  for (var item = 0; item < labels.length; item++)
                    _StepRow(
                      step: item,
                      current: step,
                      label: labels[item],
                      returnToStep: onReturn == null
                          ? null
                          : () => onReturn(item),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.step,
    required this.current,
    required this.label,
    required this.returnToStep,
  });

  final int step;
  final int current;
  final String label;
  final VoidCallback? returnToStep;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final done = current > step;
    final active = current == step;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: PreferenceDestination(
        selected: active,
        onTap: done ? returnToStep : null,
        title: label,
        leading: CircleAvatar(
          radius: isDesktop ? 11 : 14,
          backgroundColor: active ? palette.controlFill : palette.chip,
          foregroundColor: active ? palette.onControlFill : palette.muted,
          child: CheckStroke(
            checked: done,
            color: palette.accentDeep,
            size: isDesktop ? 16 : 19,
            unchecked: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('${step + 1}'),
            ),
          ),
        ),
      ),
    );
  }
}
