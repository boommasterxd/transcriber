import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/remote_provider.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/preference_layout.dart';
import '../../../widgets/privacy_policy_link.dart';
import '../../settings/api_keys_screen.dart';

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
      spacing: AppTheme.cardGap,
      children: [
        ProviderCards(
          expanded: _expandedProvider,
          onExpanded: (provider) =>
              setState(() => _expandedProvider = provider),
        ),
        PreferenceLayout.card(
          child: PrivacyPolicyLink(notice: strings.cloudNotice),
        ),
      ],
    );
  }
}
