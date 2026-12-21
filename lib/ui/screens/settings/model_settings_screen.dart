import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../state/connections_controller.dart';
import '../../../state/settings_controller.dart';
import '../../widgets/state_message.dart';
import 'api_keys_screen.dart';
import 'widgets/settings_navigation_tile.dart';
import 'widgets/settings_page.dart';
import 'widgets/summary_section.dart';
import 'widgets/transcription_section.dart';

/// Keep both task rows in the same order and grouping in setup and settings.
List<Widget> modelSections({Widget? disconnected}) => [
  disconnected ?? const TranscriptionSection(),
  SizedBox(height: AppTheme.cardGap),
  const SummarySection(),
];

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
        ...modelSections(
          disconnected: connected
              ? null
              : StateMessage(
                  icon: AppIcons.keyRound,
                  title: strings.connectFirst,
                  action: keys,
                ),
        ),
        if (connected) ...[SizedBox(height: AppTheme.cardGap), keys],
      ],
    );
  }
}
