import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_icons.dart';
import '../../../state/connections_controller.dart';
import '../../../state/settings_controller.dart';
import '../../widgets/state_message.dart';
import 'api_keys_screen.dart';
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
    final keys = SettingsNavigationTile(
      title: strings.providerConnectionsTitle,
      icon: AppIcons.keyRound,
      page: const ApiKeysScreen(),
    );
    return SettingsPage(
      title: strings.setModels,
      children: [
        if (connected)
          const TranscriptionSection()
        else
          StateMessage(
            icon: AppIcons.keyRound,
            title: strings.connectFirst,
            action: keys,
          ),
        const SizedBox(height: 16),
        const SummarySection(),
        if (connected) ...[const SizedBox(height: 24), keys],
      ],
    );
  }
}
