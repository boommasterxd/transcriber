import 'package:material_ui/material_ui.dart';

import '../../../../core/fade_edges.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/surfaces.dart';
import '../../../widgets/voice_ribbon.dart';
import '../onboarding_step_gate.dart';

/// Previous choices can be revisited. Later steps still require validation.
class SetupRail extends StatelessWidget {
  const SetupRail({
    super.key,
    required this.step,
    required this.strings,
    required this.onReturn,
    required this.languageSwitch,
  });

  final SetupStep step;
  final AppStrings strings;
  final ValueChanged<SetupStep> onReturn;
  final Widget languageSwitch;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final labels = [
      strings.setupProvider,
      strings.setupModels,
      strings.setupPreferences,
    ];
    return FadingScrollView(
      padding: const EdgeInsets.symmetric(vertical: 12),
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
            duration: AppTheme.motion(context, 400),
            curve: AppMotion.travel,
            tween: Tween(end: step.index * 0.1),
            builder: (_, phase, _) => VoiceRibbon(height: 104, phase: phase),
          ),
          const SizedBox(height: 20),
          SurfaceCard(
            padding: const EdgeInsets.all(7),
            child: Column(
              children: [
                for (final item in SetupStep.values)
                  _StepRow(
                    step: item,
                    current: step,
                    label: labels[item.index],
                    returnToStep: () => onReturn(item),
                  ),
              ],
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

  final SetupStep step;
  final SetupStep current;
  final String label;
  final VoidCallback returnToStep;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final done = current.index > step.index;
    final active = current == step;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Material(
        color: active ? palette.accentSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(17),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          selected: active,
          onTap: done ? returnToStep : null,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 1,
          ),
          leading: CircleAvatar(
            radius: 14,
            backgroundColor: active ? palette.action : palette.chip,
            foregroundColor: active ? palette.onAction : palette.muted,
            child: MotionSwap(
              value: done,
              child: done
                  ? Icon(
                      Icons.check_rounded,
                      color: palette.accentDeep,
                      size: 19,
                    )
                  : FittedBox(child: Text('${step.index + 1}')),
            ),
          ),
          title: Text(
            label,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(color: active || done ? palette.ink : palette.muted),
          ),
        ),
      ),
    );
  }
}
