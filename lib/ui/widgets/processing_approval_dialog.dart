import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/hover_icon.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/speech_preferences.dart';
import 'app_dialog.dart';
import 'processing_recipients.dart';

/// A pending result can surface long after the original picker was opened.
Future<bool> confirmRecoveredAudio(
  BuildContext context,
  AppSettings settings,
  SpeechPreferences speech,
) async {
  final strings = AppStrings.of(settings.language);
  return showDecision(
    context,
    AppDialog(
      title: strings.recoveredAudioTitle,
      symbol: const MotionIcon(AppIcons.fileAudio),
      labels: (cancel: strings.cancel, confirm: strings.recoveredAudioContinue),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(strings.recoveredAudioBody),
          const SizedBox(height: 16),
          ProcessingRecipients(
            settings: settings,
            strings: strings,
            speech: speech,
          ),
        ],
      ),
    ),
    useRootNavigator: false,
  );
}
