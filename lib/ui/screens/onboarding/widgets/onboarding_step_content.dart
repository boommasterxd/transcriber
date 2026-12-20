import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/navigation_title.dart';
import '../../../widgets/preference_layout.dart';
import '../../../widgets/voice_ribbon.dart';
import '../../settings/desktop_settings_screen.dart';
import '../../settings/settings_section_screen.dart';
import '../../settings/widgets/keyboard_section.dart';
import '../../settings/widgets/update_launch_preference.dart';
import '../onboarding_step_gate.dart';
import 'onboarding_cloud_step.dart';
import 'onboarding_models_step.dart';

class OnboardingStepContent extends StatelessWidget {
  const OnboardingStepContent({
    required this.step,
    required this.strings,
    required this.paneWidth,
    this.split = false,
    this.typing = false,
    super.key,
  });

  final SetupStep step;
  final AppStrings strings;
  final double paneWidth;
  final bool split;
  final bool typing;

  @override
  Widget build(BuildContext context) {
    final first = !split && step == SetupStep.provider;
    final viewport = MediaQuery.sizeOf(context);
    final inset = PreferenceLayout.pageInset;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MotionReveal(
          child: first && !typing && viewport.height >= 560
              ? VoiceRibbon(height: (viewport.height * 0.19).clamp(96, 188))
              : null,
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(inset, 18, inset, AppTheme.rowGap),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _heading(context, first && !typing),
              // Preferences already start with a spaced group heading.
              if (step != SetupStep.preferences)
                const SizedBox(height: AppTheme.rowGap),
              _content(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _heading(BuildContext context, bool showBrand) {
    final title = switch (step) {
      SetupStep.provider => strings.obConnectStep,
      SetupStep.models => strings.obModelsT,
      SetupStep.dictation => strings.setupDictation(desktop: isDesktop),
      SetupStep.preferences => strings.obLookT,
    };
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: AppTheme.cardInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MotionReveal(
            child: showBrand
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
              child: NavigationTitle(title),
            ),
          ),
        ],
      ),
    );
  }

  Widget _content() => switch (step) {
    SetupStep.provider => const OnboardingCloudStep(),
    SetupStep.models => const OnboardingModelsStep(),
    SetupStep.dictation =>
      isDesktop
          ? const DesktopSetupSection(onboarding: true)
          : KeyboardSection(onboarding: true, paneWidth: paneWidth),
    SetupStep.preferences => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isDesktop) const DesktopStartupSection(setup: true),
        ...appearanceAndLanguage(strings),
        if (!isDesktop) ...[
          SizedBox(height: AppTheme.cardGap),
          const UpdateLaunchPreference(),
        ],
      ],
    ),
  };
}
