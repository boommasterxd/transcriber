import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../services/dictation/dictation_platform.dart';
import '../../../../state/connections_controller.dart';
import '../../../../state/settings_controller.dart';
import '../../../keyboard/keyboard_status_loader.dart';
import '../../../widgets/content_loading.dart';
import '../../../widgets/load_failure.dart';
import '../../../widgets/state_message.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/preference_layout.dart';
import '../../../widgets/segmented_control.dart';
import '../../../widgets/tab_slide.dart';
import '../api_keys_screen.dart';
import 'dictation_model_tile.dart';
import 'dictation_preview.dart';
import 'keyboard_guide.dart';
import 'keyboard_microphone_step.dart';
import 'keyboard_setup_action.dart';
import 'pill_setup.dart';
import 'settings_rows.dart';
import 'settings_navigation_tile.dart';

enum _Input { keyboard, pill, both }

/// A shared transcription choice with independent Android setup paths.
class KeyboardSection extends ConsumerStatefulWidget {
  const KeyboardSection({
    super.key,
    this.pill = false,
    this.onboarding = false,
    this.paneWidth,
    this.platform = const KeyboardSettingsPlatform(),
  });

  final bool pill;
  final bool onboarding;
  final double? paneWidth;
  final KeyboardSettingsPlatform platform;

  @override
  ConsumerState<KeyboardSection> createState() => _KeyboardSectionState();
}

class _KeyboardSectionState extends ConsumerState<KeyboardSection> {
  static const _setupChoice = ValueKey('android-dictation-choice');
  _Input? _choice;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.onboarding) {
      _choice ??= PageStorage.maybeOf(
        context,
      )?.readState(context, identifier: _setupChoice) as _Input?;
    }
  }

  void _selectInput(int index) {
    setState(() => _choice = _Input.values[index]);
    PageStorage.maybeOf(context)
        ?.writeState(context, _choice, identifier: _setupChoice);
  }

  _Input _input(KeyboardStatus? status) {
    if (!widget.onboarding) return widget.pill ? _Input.pill : _Input.keyboard;
    if (status?.pill == null) return _Input.keyboard;
    return _choice ??= status!.pill == true
        ? status.enabled
              ? _Input.both
              : _Input.pill
        : _Input.keyboard;
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final provider = ref.watch(settingsControllerProvider).asrProvider;
    final connected =
        ref.watch(connectionsControllerProvider)[provider] == true;
    // Read both platform states in parallel. Mount the steps and their
    // footer together so the guide never travels down an unfinished form.
    Widget content(MicrophoneSetup? mic) => KeyboardStatusLoader(
      platform: widget.platform,
      builder: (context, status, actions) {
        final waiting = status == null || connected && mic == null;
        final input = _input(status);
        final pill = input == _Input.pill;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.onboarding && status?.pill != null) ...[
              AnimatedSegmentedControl(
                options: [
                  SegmentOption(strings.setupKeyboard),
                  SegmentOption(strings.setupPill),
                  SegmentOption(strings.setupBoth),
                ],
                selectedIndex: input.index,
                onChanged: _selectInput,
              ),
              const SizedBox(height: 12),
            ],
            TabSlide(
              paneWidth: widget.paneWidth,
              index: widget.onboarding && status?.pill != null
                  ? input.index
                  : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _preview(strings, input),
                  SizedBox(height: AppTheme.cardGap),
                  if (!pill || status?.pill != null) ...[
                    PreferenceLayout.card(
                      child: DictationModelTile(pill: pill),
                    ),
                    SizedBox(height: AppTheme.cardGap),
                  ],
                  if (actions.failed)
                    LoadFailure(
                      message: strings.setupReadFailed,
                      icon: AppIcons.mic,
                      strings: strings,
                      retry: actions.refresh,
                    )
                  else if (waiting)
                    ContentLoading(
                      label: strings.loading,
                      shape: LoadingShape.settings,
                    )
                  else if (pill && status.pill == null)
                    StateMessage(
                      icon: AppIcons.smartphone,
                      title: strings.pillUnavailable,
                    )
                  else
                    ..._instructions(strings, status, actions, mic, input),
                  if (!pill && (actions.failed || !waiting)) ...[
                    SizedBox(height: AppTheme.cardGap),
                    const KeyboardGuide(),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
    return connected
        ? KeyboardMicrophoneStep(strings: strings, builder: content)
        : content(null);
  }

  Widget _preview(AppStrings strings, _Input input) {
    final title = switch (input) {
      _Input.both => strings.setupBothHint,
      _Input.pill =>
        widget.onboarding ? strings.setupPillHint : strings.pillMode,
      _Input.keyboard =>
        widget.onboarding ? strings.setupKeyboardHint : strings.keyboardMode,
    };
    return MotionSize(
      child: DictationPreview(
        title: title,
        pillDraft: input == _Input.keyboard ? null : strings.dictationResult,
      ),
    );
  }

  List<Widget> _instructions(
    AppStrings strings,
    KeyboardStatus status,
    KeyboardStatusActions actions,
    MicrophoneSetup? mic,
    _Input input,
  ) {
    final activePill = input != _Input.keyboard && status.pill == true;
    return [
      if (mic == null)
        SettingsNavigationTile(
          title: strings.addKey,
          icon: AppIcons.keyRound,
          page: const ApiKeysScreen(),
        ),
      if (mic != null || activePill)
        _setup(strings, status, actions, mic, input),
      MotionReveal(
        child: activePill
            ? Padding(
                padding: EdgeInsets.symmetric(horizontal: AppTheme.cardInset)
                    .copyWith(top: 12),
                child: Text(strings.pillGesture),
              )
            : null,
      ),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: AppTheme.cardInset)
            .copyWith(top: AppTheme.rowGap),
        child: Text(
          widget.onboarding
              ? '${strings.keyboardPrivacy}\n${strings.setupOptional}'
              : strings.keyboardPrivacy,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.4),
        ),
      ),
    ];
  }

  Widget _setup(
    AppStrings strings,
    KeyboardStatus status,
    KeyboardStatusActions actions,
    MicrophoneSetup? mic,
    _Input input,
  ) {
    final granted = mic?.granted ?? false;
    return SettingsRows(
      children: [
        ?mic?.step,
        if (input != _Input.pill)
          _KeyboardSteps(
            status: status,
            strings: strings,
            actions: actions,
            microphone: granted,
          ),
        if (input != _Input.keyboard)
          PillSetup(
            step: (number: input == _Input.both ? 4 : 2, ready: granted),
            platform: widget.platform,
            strings: strings,
            status: status,
            refresh: actions.refresh,
          ),
      ],
    );
  }
}

class _KeyboardSteps extends StatelessWidget {
  const _KeyboardSteps({
    required this.status,
    required this.strings,
    required this.actions,
    required this.microphone,
  });

  final KeyboardStatus status;
  final AppStrings strings;
  final KeyboardStatusActions actions;
  final bool microphone;

  @override
  Widget build(BuildContext context) {
    final enabled = status.enabled;
    final selected = status.selected;
    return SettingsRows.embedded(
      children: [
        KeyboardSetupAction(
          number: 2,
          label: enabled
              ? strings.keyboardEnabled
              : strings.keyboardSetupEnableTitle,
          done: enabled,
          action: enabled || !microphone
              ? null
              : (
                  title: strings.keyboardSystem,
                  icon: AppIcons.externalLink,
                  invoke: actions.enable,
                  instructions: Text(
                    strings.keyboardEnableHelp(status.keyboardLabel),
                  ),
                ),
        ),
        KeyboardSetupAction(
          number: 3,
          label: selected
              ? strings.keyboardSelected
              : strings.keyboardSetupChooseTitle,
          done: selected,
          action: selected || !enabled || !microphone
              ? null
              : (
                  title: strings.keyboardPicker,
                  icon: AppIcons.keyboard,
                  invoke: actions.choose,
                  instructions: Text(
                    strings.keyboardChooseHelp(status.keyboardLabel),
                  ),
                ),
        ),
      ],
    );
  }
}
