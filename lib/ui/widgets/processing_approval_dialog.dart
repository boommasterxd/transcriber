import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/speech_preferences.dart';
import 'processing_recipients.dart';

/// A pending result can surface long after the original picker was opened.
Future<bool> confirmRecoveredAudio(
  BuildContext context,
  AppSettings settings,
  SpeechPreferences speech,
) async {
  final strings = AppStrings.of(settings.language);
  final accepted = await showDialog<bool>(
    context: context,
    animationStyle: AppTheme.overlayMotion(context),
    useRootNavigator: false,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: Text(strings.recoveredAudioTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(strings.recoveredAudioBody),
          const SizedBox(height: 8),
          ProcessingRecipients(
            settings: settings,
            strings: strings,
            speech: speech,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => _closeApproval(dialogContext, accepted: false),
          child: Text(strings.cancel),
        ),
        FilledButton(
          onPressed: () => _closeApproval(dialogContext, accepted: true),
          child: Text(strings.recoveredAudioContinue),
        ),
      ],
    ),
  );
  return accepted == true;
}

void _closeApproval(BuildContext context, {required bool accepted}) {
  if (ModalRoute.of(context)?.isCurrent == true) {
    Navigator.of(context).pop(accepted);
  }
}
