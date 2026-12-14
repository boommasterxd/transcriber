import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/edition.dart';
import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_theme.dart';
import '../../../state/settings_controller.dart';
import '../../widgets/app_scaffold.dart';
import '../../widgets/motion_transition.dart';
import '../../../state/speech_preferences_controller.dart';
import 'api_keys_screen.dart';
import 'model_settings_screen.dart';
import 'settings_section_screen.dart';
import 'speech_settings_screen.dart';
import 'updates_screen.dart';
import 'widgets/settings_navigation_tile.dart';
import 'widgets/settings_page.dart';
import 'widgets/settings_version_footer.dart';

/// Direct access to credentials, models and dictation, with inline phone preferences.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key, this.showUpdates = true});

  final bool showUpdates;

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  static const _general = SettingsSectionScreen(
    category: SettingsCategory.general,
  );
  static const _keyboard = SettingsSectionScreen(
    category: SettingsCategory.keyboard,
  );
  static const _pill = SettingsSectionScreen(category: SettingsCategory.pill);
  Widget _selected = _general;

  @override
  void initState() {
    super.initState();
    // Resolve local preferences before a destination first paints. Otherwise
    // an enabled editor briefly appears disabled while the route slides in.
    ref.read(speechPreferencesProvider);
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    return LayoutBuilder(
      builder: (context, bounds) {
        final split = bounds.maxWidth >= AppTheme.tabletMinWidth;
        final destinations = [
          if (split) (strings.setGeneral, Icons.tune_rounded, _general),
          (
            strings.setModels,
            Icons.graphic_eq_rounded,
            const ModelSettingsScreen(),
          ),
          (
            strings.speechTitle,
            Icons.spellcheck_rounded,
            const SpeechSettingsScreen(),
          ),
          (
            strings.providerConnectionsTitle,
            Icons.key_rounded,
            const ApiKeysScreen(),
          ),
          (strings.keyboardSection, Icons.keyboard_outlined, _keyboard),
          if (!standardEdition)
            (strings.pillSection, Icons.mic_none_rounded, _pill),
          if (widget.showUpdates)
            (
              strings.updates,
              Icons.system_update_rounded,
              const UpdatesScreen(),
            ),
        ];
        final menu = SettingsPage(
          title: strings.setTitle,
          isMenu: true,
          footer: const SettingsVersionFooter(),
          children: [
            for (final (label, icon, page) in destinations)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SettingsNavigationTile(
                  title: label,
                  icon: icon,
                  page: page,
                  selected: split && page == _selected,
                ),
              ),
            if (!split) ...generalPreferences(strings),
          ],
        );
        if (!split) return menu;
        return AppScaffold(
          body: SettingsPane(
            open: (page) => setState(() => _selected = page),
            child: Row(
              children: [
                SizedBox(
                  width: (bounds.maxWidth * 0.34).clamp(300, 372),
                  child: menu,
                ),
                VerticalDivider(width: 1, color: context.palette.line),
                Expanded(
                  child: MotionSwap(
                    value: _selected,
                    crossFade: true,
                    child: _selected,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
