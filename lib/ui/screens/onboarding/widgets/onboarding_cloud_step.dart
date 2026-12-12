import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/remote_provider.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/privacy_policy_link.dart';
import '../../settings/widgets/provider_connect_card.dart';

class OnboardingCloudStep extends ConsumerStatefulWidget {
  const OnboardingCloudStep({super.key});

  @override
  ConsumerState<OnboardingCloudStep> createState() =>
      _OnboardingCloudStepState();
}

class _OnboardingCloudStepState extends ConsumerState<OnboardingCloudStep> {
  RemoteProviderId? _expandedProvider;

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final provider in RemoteProviderId.values)
          Padding(
            padding: const EdgeInsets.only(bottom: AppTheme.rowGap),
            child: ProviderConnectCard(
              provider: provider,
              expanded: _expandedProvider == provider,
              onExpansionChanged: (expanded) => setState(
                () => _expandedProvider = expanded ? provider : null,
              ),
            ),
          ),
        PrivacyPolicyLink(notice: strings.cloudNotice),
      ],
    );
  }
}
