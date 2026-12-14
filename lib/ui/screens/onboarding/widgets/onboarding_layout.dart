import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/fade_edges.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/app_scaffold.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/segmented_control.dart';
import '../onboarding_step_gate.dart';
import 'onboarding_step_content.dart';
import 'setup_rail.dart';

typedef OnboardingNavigation = ({
  VoidCallback back,
  ValueChanged<SetupStep> returnToStep,
  bool changing,
  VoidCallback? next,
  ValueChanged<int> pageChanged,
});

class OnboardingLayout extends StatelessWidget {
  const OnboardingLayout({
    required this.controller,
    required this.step,
    required this.strings,
    required this.navigation,
    super.key,
  });

  final PageController controller;
  final SetupStep step;
  final AppStrings strings;
  final OnboardingNavigation navigation;

  @override
  Widget build(BuildContext context) => AppScaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: LayoutBuilder(
            builder: (_, bounds) {
              final scaled = MediaQuery.textScalerOf(context).scale(16);
              final split =
                  bounds.maxWidth >= AppTheme.tabletMinWidth &&
                  MediaQuery.sizeOf(context).height >= 540 &&
                  scaled <= 24;
              return Padding(
                padding: split ? const EdgeInsets.all(22) : EdgeInsets.zero,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (split) ...[
                      SizedBox(
                        width: (bounds.maxWidth * 0.36).clamp(268.0, 378.0),
                        child: SetupRail(
                          step: step,
                          strings: strings,
                          onReturn: navigation.returnToStep,
                          languageSwitch: _LanguageSwitch(strings: strings),
                        ),
                      ),
                      const SizedBox(width: 30),
                    ],
                    Flexible(
                      key: const ValueKey('setup-pages'),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: AppTheme.readingWidth,
                        ),
                        child: _pages(context, split),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    ),
  );

  Widget _pages(BuildContext context, bool split) {
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final showAction =
        !typing && (step != SetupStep.provider || navigation.next != null);
    return Column(
      children: [
        if (!split)
          _ProgressBar(step: step, strings: strings, onBack: navigation.back),
        Expanded(
          key: const ValueKey('setup-viewport'),
          child: PageView.builder(
            controller: controller,
            physics: const NeverScrollableScrollPhysics(),
            onPageChanged: navigation.pageChanged,
            itemCount: SetupStep.values.length,
            itemBuilder: (context, index) => _StepViewport(
              step: SetupStep.values[index],
              strings: strings,
              split: split,
              typing: typing,
              // PageView builds the next page before onPageChanged. Give it
              // its own footer immediately so centered cards keep their y.
              footer: split && showAction
                  ? _action(SetupStep.values[index])
                  : null,
            ),
          ),
        ),
        MotionReveal(
          alignment: Alignment.bottomCenter,
          child: !split && showAction ? _action(step) : null,
        ),
      ],
    );
  }

  Widget _action(SetupStep page) => Padding(
    padding: const EdgeInsets.fromLTRB(22, 8, 22, 20),
    // A page turn locks input without toggling the validity of the form.
    child: IgnorePointer(
      ignoring: navigation.changing || page != step,
      child: ExcludeSemantics(
        excluding: page != step,
        child: PillButton(
          label: page == SetupStep.preferences
              ? strings.obStart
              : strings.obNext,
          trailingIcon: page == SetupStep.preferences
              ? Icons.check_rounded
              : Icons.arrow_forward_rounded,
          onTap: page == step ? navigation.next : null,
        ),
      ),
    ),
  );
}

class _StepViewport extends StatelessWidget {
  const _StepViewport({
    required this.step,
    required this.strings,
    required this.split,
    required this.typing,
    required this.footer,
  });

  final bool split;
  final bool typing;
  final Widget? footer;

  final SetupStep step;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) => FadeEdges.builder(
    topHeight: 12,
    builder: (context, controller) => LayoutBuilder(
      builder: (context, bounds) => SingleChildScrollView(
        controller: controller,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.only(bottom: split ? 0 : 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: split ? bounds.maxHeight : 0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              OnboardingStepContent(
                step: step,
                strings: strings,
                split: split,
                typing: typing,
              ),
              MotionReveal(child: footer),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({
    required this.step,
    required this.strings,
    required this.onBack,
  });

  final SetupStep step;
  final AppStrings strings;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final control = Align(
      alignment: AlignmentDirectional.centerEnd,
      child: _LanguageSwitch(strings: strings),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
      child: LayoutBuilder(
        builder: (_, bounds) {
          final fits =
              bounds.maxWidth >=
              2 * _LanguageSwitch.preferredWidth(context) + _indicatorWidth;
          final row = Row(
            children: [
              Expanded(child: _backButton()),
              _indicator(context),
              Expanded(child: fits ? control : const SizedBox.shrink()),
            ],
          );
          return fits ? row : Column(children: [row, control]);
        },
      ),
    );
  }

  static const _indicatorWidth = 54.0;

  Widget _backButton() => Align(
    alignment: AlignmentDirectional.centerStart,
    child: MotionSwap(
      value: step == SetupStep.provider,
      alignment: AlignmentDirectional.centerStart,
      child: step == SetupStep.provider
          ? const SizedBox.shrink()
          : IconCircleButton(
              icon: Icons.arrow_back_ios_new_rounded,
              onTap: onBack,
            ),
    ),
  );

  Widget _indicator(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      container: true,
      liveRegion: true,
      label: strings.onboardingProgress(
        step.index + 1,
        SetupStep.values.length,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          for (final item in SetupStep.values)
            AnimatedContainer(
              duration: AppTheme.motion(context),
              curve: AppMotion.travel,
              width: item == step ? 26 : 8,
              height: 8,
              decoration: BoxDecoration(
                color: item.index <= step.index
                    ? palette.action
                    : palette.line2,
                borderRadius: BorderRadius.circular(5),
              ),
            ),
        ],
      ),
    );
  }
}

class _LanguageSwitch extends ConsumerWidget {
  const _LanguageSwitch({required this.strings});

  final AppStrings strings;

  static double preferredWidth(BuildContext context) =>
      (MediaQuery.textScalerOf(context).scale(13) * 4 + 24).clamp(
        102.0,
        double.infinity,
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) => SizedBox(
    width: preferredWidth(context),
    child: Semantics(
      container: true,
      label: strings.uiLang,
      explicitChildNodes: true,
      child: AnimatedSegmentedControl(
        compact: true,
        options: [
          for (final language in AppLanguage.values)
            SegmentOption(
              language.code.toUpperCase(),
              semanticLabel: strings.languageName(language),
            ),
        ],
        selectedIndex: strings.language.index,
        onChanged: (index) {
          if (index == strings.language.index) return;
          ref
              .read(settingsControllerProvider.notifier)
              .setLanguage(AppLanguage.values[index]);
        },
      ),
    ),
  );
}
