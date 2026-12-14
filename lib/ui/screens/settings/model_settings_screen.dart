import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../state/connections_controller.dart';
import '../../../state/settings_controller.dart';
import '../../../state/speech_preferences_controller.dart';
import '../../widgets/content_loading.dart';
import '../../widgets/state_message.dart';
import 'api_keys_screen.dart';
import 'speech_settings_screen.dart';
import 'widgets/remote_stage.dart';
import 'widgets/remote_stage_settings.dart';
import 'widgets/settings_navigation_tile.dart';
import 'widgets/settings_page.dart';
import 'widgets/summary_section.dart';
import 'widgets/transcription_section.dart';

/// Independent cloud provider and model choices with shared key management.
class ModelSettingsScreen extends ConsumerWidget {
  const ModelSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final connected = ref
        .watch(connectionsControllerProvider)
        .containsValue(true);
    final preparingEditor =
        connected &&
        ref.watch(
          speechPreferencesProvider.select((v) => v.isLoading && !v.hasValue),
        );
    final keys = SettingsNavigationTile(
      title: strings.providerConnectionsTitle,
      icon: Icons.key_rounded,
      page: const ApiKeysScreen(),
    );
    return SettingsPage(
      title: strings.setModels,
      children: [
        if (connected)
          const TranscriptionSection()
        else
          StateMessage(
            icon: Icons.key_rounded,
            title: strings.connectFirst,
            action: keys,
          ),
        const SizedBox(height: 16),
        const SummarySection(),
        if (preparingEditor) ...[
          const SizedBox(height: 16),
          ContentLoading(label: strings.loading, shape: LoadingShape.settings),
        ] else if (connected) ...[
          const SizedBox(height: 16),
          const RemoteStageSettings(stage: RemoteStage.cleanup),
          const SizedBox(height: 24),
          SettingsNavigationTile(
            title: strings.speechTitle,
            icon: Icons.spellcheck_rounded,
            page: const SpeechSettingsScreen(),
          ),
          const SizedBox(height: 8),
          keys,
        ],
      ],
    );
  }
}
