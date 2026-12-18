import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/fade_edges.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../state/settings_controller.dart';
import '../../../desktop/window_frame.dart';
import '../../../widgets/app_scaffold.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/segmented_control.dart';
import '../onboarding_step_gate.dart';
import 'onboarding_step_content.dart';
import 'setup_rail.dart';
import 'setup_transition.dart';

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
              final content = Padding(
                padding: split ? const EdgeInsets.all(22) : EdgeInsets.zero,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (split) ...[
                      SizedBox(
                        width: isDesktop
                            ? (bounds.maxWidth * .32).clamp(252.0, 316.0)
                            : (bounds.maxWidth * 0.36).clamp(268.0, 378.0),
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
              return WindowCaption.above(content, showCaption: split);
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
    Widget page(SetupStep item) => _StepViewport(
      step: item,
      strings: strings,
      split: split,
      typing: typing,
      footer: split && showAction ? _action(item) : null,
    );

    return Column(
      children: [
        if (!split)
          _ProgressBar(step: step, strings: strings, onBack: navigation.back),
        Expanded(
          key: const ValueKey('setup-viewport'),
          child: isDesktop
              ? SetupTransition.step(step: step, child: page(step))
              : PageView.builder(
                  controller: controller,
                  physics: const NeverScrollableScrollPhysics(),
                  onPageChanged: navigation.pageChanged,
                  itemCount: SetupStep.values.length,
                  itemBuilder: (_, index) => page(SetupStep.values[index]),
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
              ? AppIcons.check
              : AppIcons.arrowRight,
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

  // The desktop dictation page includes optional system settings. Keep the
  // way forward visible even when the list extends below the window.
  bool get _pinAction => isDesktop && step == SetupStep.dictation;

  @override
  Widget build(BuildContext context) {
    final viewport = FadeEdges.builder(topHeight: 12, builder: _content);
    if (!_pinAction) return viewport;
    return Column(
      children: [
        Expanded(
          child: ScrollbarTheme(
            data: ScrollbarTheme.of(context)
                .copyWith(thumbVisibility: const WidgetStatePropertyAll(true)),
            child: viewport,
          ),
        ),
        MotionReveal(child: footer),
      ],
    );
  }

  Widget _content(BuildContext context, ScrollController controller) =>
      LayoutBuilder(
        builder: (context, bounds) => SingleChildScrollView(
          controller: controller,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.only(bottom: split ? 0 : 24),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: split ? bounds.maxHeight : 0,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OnboardingStepContent(
                  step: step,
                  strings: strings,
                  split: split,
                  typing: typing,
                ),
                if (!_pinAction) MotionReveal(child: footer),
              ],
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
    if (isDesktop) return _desktop(context, control);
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

  static const _indicatorWidth = 68.0;

  Widget _desktop(BuildContext context, Widget control) => Padding(
    padding: EdgeInsets.fromLTRB(
      WindowFrame.edge(context),
      WindowFrame.edge(context),
      WindowFrame.trailing(context),
      8,
    ),
    child: LayoutBuilder(
      builder: (context, bounds) {
        final back = step != SetupStep.provider;
        final available =
            bounds.maxWidth -
            (back ? AppTheme.controlExtent + 8 : 0) -
            _indicatorWidth;
        final fits = available >= _LanguageSwitch.preferredWidth(context) + 8;
        final row = Row(
          children: [
            if (back) ...[_backButton(), const SizedBox(width: 8)],
            Expanded(child: WindowCaption(child: _indicator(context))),
            if (fits) control,
          ],
        );
        return fits ? row : Column(children: [row, control]);
      },
    ),
  );

  Widget _backButton() => Align(
    alignment: AlignmentDirectional.centerStart,
    child: MotionSwap(
      value: step == SetupStep.provider,
      alignment: AlignmentDirectional.centerStart,
      child: step == SetupStep.provider
          ? const SizedBox.shrink()
          : IconCircleButton(icon: AppIcons.chevronLeft, onTap: onBack),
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
              duration: AppTheme.motion(context, AppMotion.selection),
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
