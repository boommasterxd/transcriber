import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../data/catalog/dictation_mode.dart';
import '../../../../data/catalog/model_name.dart';
import '../../../../data/catalog/remote_catalog.dart';
import '../../../../data/models/remote_provider.dart';
import '../../../../state/dictation_display.dart';
import '../../../../services/dictation/dictation_platform.dart';
import '../../../../state/connections_controller.dart';
import '../../../../state/settings_controller.dart';
import '../../../keyboard/keyboard_status_loader.dart';
import '../../../widgets/content_loading.dart';
import '../../../widgets/load_failure.dart';
import '../../../widgets/model_label.dart';
import '../../../widgets/state_message.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/preference_layout.dart';
import '../../../widgets/provider_logo.dart';
import '../api_keys_screen.dart';
import 'dictation_preview.dart';
import 'keyboard_guide.dart';
import 'keyboard_microphone_step.dart';
import 'keyboard_setup_action.dart';
import 'pill_setup.dart';
import 'remote_stage.dart';
import 'remote_stage_settings.dart';
import 'settings_rows.dart';
import 'settings_navigation_tile.dart';

/// A shared transcription choice with independent Android setup paths.
class KeyboardSection extends ConsumerWidget {
  const KeyboardSection({
    super.key,
    this.pill = false,
    this.onboarding = false,
    this.platform = const KeyboardSettingsPlatform(),
  });

  final bool pill;
  final bool onboarding;
  final KeyboardSettingsPlatform platform;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final provider = ref.watch(settingsControllerProvider).asrProvider;
    final connected =
        ref.watch(connectionsControllerProvider)[provider] == true;
    // Read both platform states in parallel. Mount the steps and their
    // footer together so the guide never travels down an unfinished form.
    Widget content(MicrophoneSetup? mic) => KeyboardStatusLoader(
      platform: platform,
      builder: (context, status, actions) {
        final waiting = status == null || connected && mic == null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DictationPreview(
              pill: pill,
              animate: !onboarding,
              title: pill ? strings.pillMode : strings.keyboardMode,
            ),
            const SizedBox(height: 16),
            if (!pill || status?.pill != null) ...[
              DictationModelTile(pill: pill),
              const SizedBox(height: 14),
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
              ..._instructions(context, strings, status, actions, mic),
            if (!pill && (actions.failed || !waiting)) ...[
              const SizedBox(height: 16),
              const KeyboardGuide(),
            ],
          ],
        );
      },
    );
    return connected
        ? KeyboardMicrophoneStep(strings: strings, builder: content)
        : content(null);
  }

  List<Widget> _instructions(
    BuildContext context,
    AppStrings strings,
    KeyboardStatus status,
    KeyboardStatusActions actions,
    MicrophoneSetup? mic,
  ) {
    final activePill = pill && status.pill == true;
    return [
      if (mic == null)
        SettingsNavigationTile(
          title: strings.addKey,
          icon: AppIcons.keyRound,
          page: const ApiKeysScreen(),
        ),
      if (mic != null || activePill) _setup(strings, status, actions, mic),
      MotionReveal(
        child: activePill
            ? Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: PreferenceLayout.inset,
                ).copyWith(top: 12),
                child: Text(strings.pillGesture),
              )
            : null,
      ),
      Padding(
        padding: PreferenceLayout.padding.copyWith(bottom: 0),
        child: Text(
          strings.keyboardPrivacy,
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
  ) {
    Widget next(bool granted) => pill
        ? PillSetup(
            platform: platform,
            strings: strings,
            status: status,
            microphone: granted,
            refresh: actions.refresh,
          )
        : _KeyboardSteps(
            status: status,
            strings: strings,
            actions: actions,
            microphone: granted,
          );
    return SettingsRows(children: [?mic?.step, next(mic?.granted ?? false)]);
  }
}

class DictationModelTile extends ConsumerWidget {
  const DictationModelTile({required this.pill, super.key});

  final bool pill;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final settings = ref.watch(settingsControllerProvider);
    final provider = settings.asrProvider;
    final modelId = settings.asrModelId(provider);
    final target = ref.watch(
      dictationDisplayProvider((provider: provider, pill: pill)),
    )(modelId);
    final dictationId = target.id;
    final connections = ref.watch(connectionsControllerProvider);
    final providers = RemoteCatalog.asrProviders
        .where((p) => connections[p] == true)
        .toList();
    final type = Theme.of(context).textTheme;
    return PreferenceLayout.focus(
      Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: PreferenceLayout.radius,
          onTap: providers.isEmpty
              ? null
              : () => chooseRemoteModel(
                  RemoteStage.transcription,
                  context,
                  ref,
                  (provider: provider, modelId: modelId),
                  providers,
                  pill: pill,
                ),
          child: Padding(
            padding: PreferenceLayout.padding,
            child: Row(
              children: [
                MotionSwap(
                  value: provider,
                  child: ProviderLogo(provider: provider, size: 30),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(strings.dictationDefault, style: type.bodySmall),
                      const SizedBox(height: 2),
                      MotionSwap(
                        value: (provider, dictationId),
                        alignment: AlignmentDirectional.centerStart,
                        child: ModelLabel(
                          dictationId == modelId
                              ? ref.watch(transcriptionNameProvider)
                              : modelName(dictationId),
                          style: type.titleMedium,
                        ),
                      ),
                      const SizedBox(height: 3),
                      _DeliveryLabel(strings, provider, target.mode, pill),
                    ],
                  ),
                ),
                if (providers.isNotEmpty)
                  const PreferenceIcon(AppIcons.chevronRight),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DeliveryLabel extends StatelessWidget {
  const _DeliveryLabel(this.strings, this.provider, this.mode, this.pill);
  final AppStrings strings;
  final RemoteProviderId provider;
  final DictationMode mode;
  final bool pill;

  @override
  Widget build(BuildContext context) {
    final name = RemoteCatalog.provider(provider).name;
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.35);
    final text = strings.dictationTransfer(mode, name, pill: pill);
    return MotionSize(
      alignment: AlignmentDirectional.topStart,
      child: MotionSwap(
        value: text,
        alignment: AlignmentDirectional.topStart,
        child: Text(text, style: style),
      ),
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
    return SettingsRows(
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
