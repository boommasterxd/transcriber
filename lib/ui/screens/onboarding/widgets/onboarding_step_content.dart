import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/surfaces.dart';
import '../../../widgets/voice_ribbon.dart';
import '../../settings/desktop_settings_screen.dart';
import '../../settings/widgets/appearance_section.dart';
import '../../settings/widgets/keyboard_section.dart';
import '../../settings/widgets/language_section.dart';
import '../../settings/widgets/update_launch_preference.dart';
import '../onboarding_step_gate.dart';
import 'onboarding_cloud_step.dart';
import 'onboarding_models_step.dart';

class OnboardingStepContent extends StatelessWidget {
  const OnboardingStepContent({
    required this.step,
    required this.strings,
    this.split = false,
    this.typing = false,
    super.key,
  });

  final SetupStep step;
  final AppStrings strings;
  final bool split;
  final bool typing;

  @override
  Widget build(BuildContext context) {
    final first = !split && step == SetupStep.provider;
    final viewport = MediaQuery.sizeOf(context);
    final title = switch (step) {
      SetupStep.provider => strings.obConnectStep,
      SetupStep.models => strings.obModelsT,
      SetupStep.dictation => strings.setupDictation(desktop: isDesktop),
      SetupStep.preferences => strings.obLookT,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MotionReveal(
          child: first && !typing && viewport.height >= 560
              ? VoiceRibbon(height: (viewport.height * 0.19).clamp(96, 188))
              : null,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTheme.gutter,
            18,
            AppTheme.gutter,
            24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MotionReveal(
                child: first && !typing
                    ? Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          strings.appName,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      )
                    : null,
              ),
              MotionSize(
                child: MotionSwap(
                  value: title,
                  alignment: AlignmentDirectional.centerStart,
                  child: ScreenTitle(title, large: true),
                ),
              ),
              const SizedBox(height: AppTheme.groupGap),
              switch (step) {
                SetupStep.provider => const OnboardingCloudStep(),
                SetupStep.models => const OnboardingModelsStep(),
                SetupStep.dictation =>
                  isDesktop
                      ? const DesktopSetupSection(onboarding: true)
                      : const KeyboardSection(onboarding: true),
                SetupStep.preferences => const Column(
                  children: [
                    LanguageSection(),
                    SizedBox(height: AppTheme.rowGap),
                    AppearanceSection(),
                    SizedBox(height: AppTheme.rowGap),
                    UpdateLaunchPreference(),
                  ],
                ),
              },
            ],
          ),
        ),
      ],
    );
  }
}
