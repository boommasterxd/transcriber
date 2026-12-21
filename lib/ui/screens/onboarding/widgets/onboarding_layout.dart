import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/fade_edges.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../state/settings_controller.dart';
import '../../../desktop/window_frame.dart';
import '../../../widgets/app_scaffold.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/hover_group.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/page_dots.dart';
import '../../../widgets/preference_layout.dart';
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
    body: SafeArea(child: LayoutBuilder(builder: _layout)),
  );

  Widget _layout(BuildContext context, BoxConstraints bounds) {
    final width = bounds.maxWidth;
    final split =
        width >= AppTheme.tabletMinWidth &&
        MediaQuery.heightOf(context) >= 540 &&
        MediaQuery.textScalerOf(context).scale(16) <= 24;
    final rail = split ? _railWidth(width) : 0.0;
    final gap = split ? 30.0 : 0.0;
    final inset = split ? 22.0 : 0.0;
    final margin = math.max(
      inset,
      (width - rail - gap - PreferenceLayout.contentWidth) / 2,
    );
    final padding = EdgeInsets.only(
      left: split ? gap / 2 : margin,
      right: margin,
    );
    // The desktop caption already reserves the full window control strip.
    final content = Padding(
      padding: EdgeInsets.symmetric(vertical: isDesktop ? 0 : inset),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (split)
            SizedBox(
              width: margin + rail + gap / 2,
              child: SetupRail(
                padding: EdgeInsets.fromLTRB(margin, 12, gap / 2, 12),
                progress: (
                  step: step.index,
                  onReturn: (i) => navigation.returnToStep(SetupStep.values[i]),
                ),
                labels: [
                  strings.setupProvider,
                  strings.setupModels,
                  strings.desktopDictation,
                  strings.setupPreferences,
                ],
                strings: strings,
                languageSwitch: _LanguageSwitch(strings: strings),
              ),
            ),
          Expanded(
            key: const ValueKey('setup-pages'),
            child: _pages(context, split, padding),
          ),
        ],
      ),
    );
    return WindowCaption.above(content, showCaption: split);
  }

  double _railWidth(double width) => isDesktop
      ? (width * .32).clamp(252.0, 316.0)
      : (math.min(width, 1040.0) * .36).clamp(268.0, 378.0);

  Widget _pages(BuildContext context, bool split, EdgeInsets padding) {
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final showAction =
        !typing && (step != SetupStep.provider || navigation.next != null);
    Widget page(SetupStep item) => _StepViewport(
      padding: padding,
      step: item,
      strings: strings,
      split: split,
      typing: typing,
    );

    return Column(
      children: [
        if (!split)
          Padding(
            padding: padding,
            child: _ProgressBar(
              step: step,
              pages: isDesktop ? null : controller,
              strings: strings,
              onBack: navigation.back,
            ),
          ),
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
          child: showAction
              ? Padding(padding: padding, child: _action())
              : null,
        ),
      ],
    );
  }

  Widget _action() => Padding(
    padding: EdgeInsets.symmetric(horizontal: PreferenceLayout.pageInset)
        .copyWith(top: 8, bottom: 20),
    // A page turn locks input without toggling the validity of the form.
    child: IgnorePointer(
      ignoring: navigation.changing,
      child: PillButton(
        label: step == SetupStep.preferences ? strings.obStart : strings.obNext,
        trailingIcon: step == SetupStep.preferences
            ? AppIcons.check
            : AppIcons.arrowRight,
        onTap: navigation.next,
      ),
    ),
  );
}

class _StepViewport extends StatelessWidget {
  const _StepViewport({
    required this.padding,
    required this.step,
    required this.strings,
    required this.split,
    required this.typing,
  });

  final EdgeInsets padding;
  final bool split;
  final bool typing;

  final SetupStep step;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final viewport = FadeEdges.builder(
      topHeight: 12,
      bottomHeight: 12,
      builder: _content,
    );
    if (!isDesktop) return viewport;
    return ScrollbarTheme(
      data: ScrollbarTheme.of(context)
          .copyWith(thumbVisibility: const WidgetStatePropertyAll(true)),
      child: viewport,
    );
  }

  // Keep the controls anchored when an editor or example changes height.
  Widget _content(BuildContext context, ScrollController controller) =>
      HoverGroup(
        child: SingleChildScrollView(
          controller: controller,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: padding,
          child: LayoutBuilder(
            builder: (_, bounds) => OnboardingStepContent(
              step: step,
              strings: strings,
              split: split,
              typing: typing,
              paneWidth: bounds.maxWidth + padding.horizontal,
            ),
          ),
        ),
      );
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({
    required this.step,
    required this.pages,
    required this.strings,
    required this.onBack,
  });

  final SetupStep step;
  final PageController? pages;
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
              2 * SetupLanguageSwitch.preferredWidth(context) + _indicatorWidth;
          final row = Row(
            children: [
              Expanded(child: _backButton()),
              _indicator,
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
        // Reserve the back button's space even on the first step so that
        // navigation never shifts the indicator or the language switch.
        final available =
            bounds.maxWidth - AppTheme.controlExtent - 8 - _indicatorWidth;
        final fits =
            available >= SetupLanguageSwitch.preferredWidth(context) + 8;
        final row = Row(
          children: [
            SizedBox(width: AppTheme.controlExtent, child: _backButton()),
            const SizedBox(width: 8),
            Expanded(child: WindowCaption(child: _indicator)),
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

  Widget get _indicator {
    return Semantics(
      container: true,
      liveRegion: true,
      label: strings.onboardingProgress(
        step.index + 1,
        SetupStep.values.length,
      ),
      child: PageDots.setup(
        count: SetupStep.values.length,
        index: step.index,
        pages: pages,
      ),
    );
  }
}

class SetupLanguageSwitch extends StatelessWidget {
  const SetupLanguageSwitch({
    super.key,
    required this.strings,
    required this.onChanged,
  });

  final ValueChanged<AppLanguage> onChanged;

  final AppStrings strings;

  static double preferredWidth(BuildContext context) =>
      (MediaQuery.textScalerOf(context).scale(13) * 4 + 24).clamp(
        102.0,
        double.infinity,
      );

  @override
  Widget build(BuildContext context) => SizedBox(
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
          onChanged(AppLanguage.values[index]);
        },
      ),
    ),
  );
}

class _LanguageSwitch extends ConsumerWidget {
  const _LanguageSwitch({required this.strings});
  final AppStrings strings;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SetupLanguageSwitch(
    strings: strings,
    onChanged: (value) =>
        ref.read(settingsControllerProvider.notifier).setLanguage(value),
  );
}
