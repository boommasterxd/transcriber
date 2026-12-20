import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/transcription_language.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/segmented_control.dart';
import '../../../widgets/preference_layout.dart';
import '../../../widgets/surfaces.dart';

/// Language choices use the same layout in setup and in settings.
class LanguageSection extends ConsumerWidget {
  const LanguageSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(stringsProvider);
    final languages = ref.watch(
      settingsControllerProvider.select(
        (settings) => (
          app: settings.language,
          transcription: settings.transcriptionLanguage,
        ),
      ),
    );
    final ctrl = ref.read(settingsControllerProvider.notifier);

    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppTheme.cardInset,
        children: [
          PreferenceField(
            label: t.uiLang,
            child: AnimatedSegmentedControl(
              options: [
                for (final lang in AppLanguage.values)
                  SegmentOption(t.languageName(lang)),
              ],
              selectedIndex: languages.app == AppLanguage.de ? 0 : 1,
              onChanged: (i) =>
                  ctrl.setLanguage(i == 0 ? AppLanguage.de : AppLanguage.en),
            ),
          ),
          PreferenceField(
            label: t.transLang,
            child: AnimatedSegmentedControl(
              options: [
                for (final language in TranscriptionLanguage.values)
                  SegmentOption(switch (language) {
                    TranscriptionLanguage.auto => t.languageAuto,
                    TranscriptionLanguage.de => t.languageName(AppLanguage.de),
                    TranscriptionLanguage.en => t.languageName(AppLanguage.en),
                  }),
              ],
              selectedIndex: languages.transcription.index,
              onChanged: (i) => ctrl.setTranscriptionLanguage(
                TranscriptionLanguage.values[i],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
