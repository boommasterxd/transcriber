import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../state/settings_controller.dart';
import '../../widgets/preference_layout.dart';
import 'widgets/appearance_section.dart';
import 'widgets/feature_tip_settings.dart';
import 'widgets/keyboard_section.dart';
import 'widgets/language_section.dart';
import 'widgets/privacy_section.dart';
import 'widgets/settings_page.dart';

enum SettingsCategory { keyboard, pill, general }

List<Widget> appearanceAndLanguage(AppStrings strings) => [
  PreferenceHeading(strings.setAppear),
  const SizedBox(height: 6),
  const AppearanceSection(),
  PreferenceHeading(strings.setLang),
  const LanguageSection(),
];

List<Widget> generalPreferences(AppStrings strings) => [
  ...appearanceAndLanguage(strings),
  PreferenceHeading(strings.setPriv),
  const PrivacySection(),
  PreferenceHeading(strings.hintTitle),
  const FeatureTipSettings(),
];

class SettingsSectionScreen extends ConsumerWidget {
  const SettingsSectionScreen({super.key, required this.category});

  final SettingsCategory category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    if (category == SettingsCategory.pill) {
      return SettingsPage(
        title: strings.pillSection,
        children: const [KeyboardSection(pill: true)],
      );
    }
    final keyboard = category == SettingsCategory.keyboard;
    return SettingsPage(
      title: keyboard ? strings.keyboardSection : strings.setGeneral,
      children: keyboard
          ? const [KeyboardSection()]
          : generalPreferences(strings),
    );
  }
}
