import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../data/models/transcription_language.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/segmented_control.dart';
import '../../../widgets/preference_layout.dart';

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

    return Padding(
      padding: PreferenceLayout.padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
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
          const SizedBox(height: 22),
          PreferenceField(
            label: t.transLang,
            child: AnimatedSegmentedControl(
              options: [
                SegmentOption(t.languageAuto),
                SegmentOption(t.languageName(AppLanguage.de)),
                SegmentOption(t.languageName(AppLanguage.en)),
              ],
              selectedIndex: switch (languages.transcription) {
                TranscriptionLanguage.auto => 0,
                TranscriptionLanguage.de => 1,
                TranscriptionLanguage.en => 2,
              },
              onChanged: (i) => ctrl.setTranscriptionLanguage(switch (i) {
                1 => TranscriptionLanguage.de,
                2 => TranscriptionLanguage.en,
                _ => TranscriptionLanguage.auto,
              }),
            ),
          ),
        ],
      ),
    );
  }
}
