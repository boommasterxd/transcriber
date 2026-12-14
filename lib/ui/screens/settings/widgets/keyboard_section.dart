import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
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
import '../../../widgets/reserved_space.dart';
import '../../../widgets/state_message.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/provider_logo.dart';
import '../../../widgets/surfaces.dart';
import '../api_keys_screen.dart';
import 'dictation_preview.dart';
import 'keyboard_guide.dart';
import 'keyboard_microphone_step.dart';
import 'keyboard_setup_action.dart';
import 'pill_setup.dart';
import 'remote_stage.dart';
import 'remote_stage_settings.dart';
import 'settings_navigation_tile.dart';

/// A shared transcription choice with independent Android setup paths.
class KeyboardSection extends ConsumerWidget {
  const KeyboardSection({
    super.key,
    this.pill = false,
    this.platform = const KeyboardSettingsPlatform(),
  });

  final bool pill;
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
              title: pill ? strings.pillMode : strings.keyboardMode,
            ),
            const SizedBox(height: 16),
            if (!pill || status?.pill != null) ...[
              _DefaultModel(pill: pill),
              const SizedBox(height: 14),
            ],
            if (actions.failed)
              LoadFailure(
                message: strings.setupReadFailed,
                icon: Icons.settings_voice_outlined,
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
                icon: Icons.phone_android_rounded,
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
          icon: Icons.key_rounded,
          page: const ApiKeysScreen(),
        ),
      if (mic != null || activePill) _setup(strings, status, actions, mic),
      MotionReveal(
        child: activePill
            ? Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
                child: Text(strings.pillGesture),
              )
            : null,
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(5, 14, 5, 0),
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
    return SurfaceCard(
      clip: true,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (mic != null) ...[
              mic.step,
              const Divider(height: 1, indent: 18, endIndent: 18),
            ],
            next(mic?.granted ?? false),
          ],
        ),
      ),
    );
  }
}

class _DefaultModel extends ConsumerWidget {
  const _DefaultModel({required this.pill});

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
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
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
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Row(
            children: [
              MotionSwap(
                value: provider,
                child: ProviderLogo(provider: provider, size: 30),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: MotionSwap(
                  value: (provider, dictationId),
                  alignment: AlignmentDirectional.centerStart,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(strings.dictationDefault, style: type.bodySmall),
                      const SizedBox(height: 2),
                      ModelLabel(
                        dictationId == modelId
                            ? ref.watch(transcriptionNameProvider)
                            : modelName(dictationId),
                        style: type.titleMedium,
                      ),
                      const SizedBox(height: 3),
                      _DeliveryLabel(strings, provider, target.mode, pill),
                    ],
                  ),
                ),
              ),
              if (providers.isNotEmpty)
                Icon(Icons.chevron_right_rounded, color: context.palette.muted),
            ],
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
    Widget label(DictationMode value) =>
        Text(strings.dictationTransfer(value, name, pill: pill), style: style);
    return ReservedSpace(
      alignment: AlignmentDirectional.topStart,
      sample: Stack(
        children: [for (final value in DictationMode.values) label(value)],
      ),
      child: label(mode),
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
    return Column(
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
                  icon: Icons.open_in_new_rounded,
                  invoke: actions.enable,
                  instructions: Text(
                    strings.keyboardEnableHelp(status.keyboardLabel),
                  ),
                ),
        ),
        const Divider(height: 1, indent: 18, endIndent: 18),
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
                  icon: Icons.keyboard_alt_outlined,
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
