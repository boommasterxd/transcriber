import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../data/catalog/remote_catalog.dart';
import '../../../../services/dictation/dictation_platform.dart';
import '../../../../services/dictation/live_transcription.dart';
import '../../../../state/connections_controller.dart';
import '../../../../state/settings_controller.dart';
import '../../../keyboard/keyboard_status_loader.dart';
import '../../../widgets/provider_logo.dart';
import '../../../widgets/surfaces.dart';
import '../api_keys_screen.dart';
import 'keyboard_microphone_step.dart';
import 'keyboard_setup_action.dart';
import 'settings_navigation_tile.dart';

/// Android controls the active input method. Re-read it after system actions.
class KeyboardSection extends ConsumerWidget {
  const KeyboardSection({
    super.key,
    this.platform = const KeyboardSettingsPlatform(),
  });

  final KeyboardSettingsPlatform platform;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final settings = ref.watch(settingsControllerProvider);
    final provider = settings.asrProvider;
    final connected = ref.watch(
      connectionsControllerProvider.select((keys) => keys[provider] == true),
    );
    final type = Theme.of(context).textTheme;
    return KeyboardStatusLoader(
      platform: platform,
      builder: (context, status, actions) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ProviderLogo(provider: provider, size: 32),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      RemoteCatalog.provider(provider).name,
                      style: type.titleMedium,
                    ),
                    Text(
                      LiveDictationModelCatalog.modelFor(settings),
                      style: type.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: strings.retry,
                onPressed: actions.refresh,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (!connected) ...[
            SettingsNavigationTile(
              title: strings.addKey,
              icon: Icons.key_rounded,
              page: const ApiKeysScreen(),
            ),
            const SizedBox(height: 12),
          ],
          _KeyboardSteps(status: status, strings: strings, actions: actions),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 16, 4, 0),
            child: Text(strings.keyboardPrivacy, style: type.bodySmall),
          ),
        ],
      ),
    );
  }
}

class _KeyboardSteps extends StatelessWidget {
  const _KeyboardSteps({
    required this.status,
    required this.strings,
    required this.actions,
  });

  final KeyboardStatus? status;
  final AppStrings strings;
  final KeyboardStatusActions actions;

  @override
  Widget build(BuildContext context) {
    final enabled = status?.enabled == true;
    final selected = status?.selected == true;
    return SurfaceCard(
      clip: true,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            KeyboardSetupAction(
              label: enabled
                  ? strings.keyboardEnabled
                  : strings.keyboardSetupEnableTitle,
              done: enabled,
              onTap: enabled ? null : actions.enable,
            ),
            Divider(height: 1, indent: 58, color: context.palette.line),
            KeyboardSetupAction(
              label: selected
                  ? strings.keyboardSelected
                  : strings.keyboardSetupChooseTitle,
              done: selected,
              onTap: enabled && !selected ? actions.choose : null,
            ),
            Divider(height: 1, indent: 58, color: context.palette.line),
            KeyboardMicrophoneStep(strings: strings),
          ],
        ),
      ),
    );
  }
}
