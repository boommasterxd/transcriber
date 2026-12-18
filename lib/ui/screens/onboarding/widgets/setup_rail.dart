import 'package:material_ui/material_ui.dart';

import '../../../../core/fade_edges.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../widgets/motion_icons.dart';
import '../../../widgets/preference_layout.dart';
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
      isDesktop ? strings.desktopDictation : strings.keyboardSection,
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
            duration: AppTheme.motion(context, AppMotion.expand),
            curve: AppMotion.travel,
            tween: Tween(end: step.index * 0.1),
            builder: (_, phase, _) => VoiceRibbon(height: 104, phase: phase),
          ),
          const SizedBox(height: 20),
          Column(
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
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: PreferenceDestination(
        selected: active,
        onTap: done ? returnToStep : null,
        title: label,
        leading: CircleAvatar(
          radius: isDesktop ? 11 : 14,
          backgroundColor: active ? palette.action : palette.chip,
          foregroundColor: active ? palette.onAction : palette.muted,
          child: CheckStroke(
            checked: done,
            color: palette.accentDeep,
            size: isDesktop ? 16 : 19,
            unchecked: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('${step.index + 1}'),
            ),
          ),
        ),
      ),
    );
  }
}
