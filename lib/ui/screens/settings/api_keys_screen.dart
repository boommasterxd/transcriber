import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/models/remote_provider.dart';
import '../../../state/settings_controller.dart';
import '../../widgets/preference_layout.dart';
import '../../widgets/surfaces.dart';
import 'widgets/provider_connect_card.dart';
import 'widgets/settings_page.dart';

/// One credential editor per provider, shared by both processing stages.
class ApiKeysScreen extends ConsumerWidget {
  const ApiKeysScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SettingsPage(
    title: ref.watch(stringsProvider).providerConnectionsTitle,
    children: const [ProviderCards()],
  );
}

/// Setup keeps a single editor open. Settings let each card expand independently.
class ProviderCards extends StatelessWidget {
  const ProviderCards({super.key, this.expanded, this.onExpanded});

  final RemoteProviderId? expanded;
  final ValueChanged<RemoteProviderId?>? onExpanded;

  @override
  Widget build(BuildContext context) {
    final select = onExpanded;
    return PreferenceLayout(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppTheme.cardGap,
        children: [
          for (final provider in RemoteProviderId.values)
            SurfaceCard(
              padding: EdgeInsets.zero,
              child: ProviderConnectCard(
                provider: provider,
                expanded: select == null ? null : expanded == provider,
                onExpansionChanged: select == null
                    ? null
                    : (open) => select(open ? provider : null),
              ),
            ),
        ],
      ),
    );
  }
}
