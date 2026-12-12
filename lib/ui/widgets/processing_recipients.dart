import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_palette.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/remote_provider.dart';
import '../../services/processing/processing_profile.dart';
import 'provider_logo.dart';

/// Keep the two data transfers visible at the point of confirmation.
class ProcessingRecipients extends StatelessWidget {
  const ProcessingRecipients({
    super.key,
    required this.settings,
    required this.strings,
  });

  final AppSettings settings;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final profile = ProcessingProfile.resolve(settings);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Recipient(
          provider: profile.asr.provider,
          label: strings.shareAudioRecipient(profile.asr.providerName),
        ),
        if (settings.summarizeEnabled) ...[
          const SizedBox(height: 14),
          _Recipient(
            provider: profile.summary.provider,
            label: strings.shareTranscriptRecipient(
              profile.summary.providerName,
            ),
          ),
        ],
      ],
    );
  }
}

class _Recipient extends StatelessWidget {
  const _Recipient({required this.provider, required this.label});
  final RemoteProviderId provider;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      CircleAvatar(
        backgroundColor: context.palette.accentSoft,
        foregroundColor: context.palette.accentDeep,
        radius: 19,
        child: ProviderLogo(provider: provider, size: 20),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
      ),
    ],
  );
}
