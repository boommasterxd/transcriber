import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/edition.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/platform.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../state/settings_controller.dart';
import '../../widgets/app_scaffold.dart';
import '../../widgets/motion_transition.dart';
import '../../widgets/selection_track.dart';
import '../../../state/speech_preferences_controller.dart';
import 'api_keys_screen.dart';
import 'desktop_settings_screen.dart';
import 'model_settings_screen.dart';
import 'settings_section_screen.dart';
import 'speech_settings_screen.dart';
import 'updates_screen.dart';
import 'widgets/settings_navigation_tile.dart';
import 'widgets/settings_page.dart';
import 'widgets/settings_version_footer.dart';

/// Direct access to credentials, models and dictation, with inline phone preferences.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key, this.showUpdates = true, this.initialPage});

  final bool showUpdates;
  final Widget? initialPage;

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
  late Widget? _selected = widget.initialPage;
  final _history = <Widget>[];

  // A shortcut can create the same destination with a different initial tab.
  static Object _section(Widget page) =>
      page is SettingsSectionScreen ? page.category : page.runtimeType;

  void _open(Widget page, bool split) {
    final current = _selected;
    if (split && _section(current ?? _general) == _section(page)) return;
    FocusScope.of(context).unfocus();
    if (split) {
      _history.clear();
    } else if (current != null) {
      _history.add(current);
    }
    setState(() => _selected = page);
  }

  double _menuWidth(BuildContext context, double width) {
    if (!isDesktop) return (width * .34).clamp(300, 372);
    // Reserve room for the back button and a scaled navigation title.
    final minimum = (76 + MediaQuery.textScalerOf(context).scale(112)).clamp(
      256.0,
      308.0,
    );
    return (width * .265).clamp(minimum, 308);
  }

  @override
  void initState() {
    super.initState();
    // Prepare the saved speeds and cleanup modes before opening a destination.
    ref.read(speechPreferencesProvider);
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    return LayoutBuilder(
      builder: (context, bounds) {
        final split = bounds.maxWidth >= AppTheme.tabletMinWidth;
        final destinations = [
          if (split) (strings.setGeneral, AppIcons.slidersHorizontal, _general),
          (strings.setModels, AppIcons.audioLines, const ModelSettingsScreen()),
          (
            strings.speechTitle,
            AppIcons.spellCheck,
            const SpeechSettingsScreen(),
          ),
          (
            strings.providerConnectionsTitle,
            AppIcons.keyRound,
            const ApiKeysScreen(),
          ),
          if (isDesktop)
            (
              strings.desktopDictation,
              AppIcons.mic,
              const DesktopSettingsScreen(),
            )
          else
            (strings.keyboardSection, AppIcons.keyboard, _keyboard),
          if (!isDesktop && !standardEdition)
            (strings.pillSection, AppIcons.mic, _pill),
          if (widget.showUpdates)
            (strings.updates, AppIcons.monitorDown, const UpdatesScreen()),
        ];
        final selection = split ? _section(_selected ?? _general) : null;
        final menu = SettingsPage(
          title: strings.setTitle,
          isMenu: true,
          footer: const SettingsVersionFooter(),
          children: [
            SelectionTrack(
              value: selection,
              child: Column(
                spacing: split ? 4 : 0,
                children: [
                  for (final (label, icon, page) in destinations)
                    SettingsNavigationTile(
                      title: label,
                      icon: icon,
                      page: page,
                      inRail: split,
                      selected: selection == _section(page),
                    ),
                ],
              ),
            ),
            if (!split) ...generalPreferences(strings),
          ],
        );
        // A section opened on a phone must stay in the same navigator
        // when rotation or a larger window makes room for the menu.
        return _panes(context, menu, bounds.maxWidth, split);
      },
    );
  }

  // Keep the detail subtree in place across resizes. Rebuilding the route
  // would discard an unfinished dictionary entry or provider key.
  Widget _panes(BuildContext context, Widget menu, double width, bool split) {
    final page = _selected ?? (split ? _general : menu);
    final goBack =
        !split &&
        (_history.isNotEmpty ||
            (widget.initialPage == null && _selected != null));
    return PopScope<void>(
      canPop: !goBack,
      onPopInvokedWithResult: (popped, _) {
        if (popped || !goBack) return;
        setState(
          () => _selected = _history.isEmpty ? null : _history.removeLast(),
        );
      },
      child: AppScaffold(
        body: SettingsPane(
          split: split,
          open: (page) => _open(page, split),
          child: Row(
            children: [
              if (split) ...[
                SizedBox(width: _menuWidth(context, width), child: menu),
                const VerticalDivider(width: 1),
              ],
              Expanded(
                child: MotionSwap(
                  value: _section(page),
                  crossFade: true,
                  child: page,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
