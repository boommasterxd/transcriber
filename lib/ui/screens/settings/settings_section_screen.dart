import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../state/settings_controller.dart';
import '../../widgets/surfaces.dart';
import 'widgets/appearance_section.dart';
import 'widgets/feature_tip_settings.dart';
import 'widgets/keyboard_guide.dart';
import 'widgets/keyboard_section.dart';
import 'widgets/language_section.dart';
import 'widgets/privacy_section.dart';
import 'widgets/settings_page.dart';

enum SettingsCategory { keyboard, pill, general }

List<Widget> generalPreferences(AppStrings strings) => [
  SectionLabel(strings.setAppear),
  const AppearanceSection(),
  SectionLabel(strings.setLang),
  const LanguageSection(),
  SectionLabel(strings.hintTitle),
  const FeatureTipSettings(),
  SectionLabel(strings.setPriv),
  const PrivacySection(),
];

class SettingsSectionScreen extends ConsumerWidget {
  const SettingsSectionScreen({super.key, required this.category});

  final SettingsCategory category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final pill = category == SettingsCategory.pill;
    return SettingsPage(
      title: switch (category) {
        SettingsCategory.keyboard => strings.keyboardSection,
        SettingsCategory.pill => strings.pillSection,
        SettingsCategory.general => strings.setGeneral,
      },
      children: category == SettingsCategory.general
          ? generalPreferences(strings)
          : [
              KeyboardSection(pill: pill),
              if (!pill) ...[const SizedBox(height: 16), const KeyboardGuide()],
            ],
    );
  }
}
