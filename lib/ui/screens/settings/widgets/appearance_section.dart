import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../data/models/app_accent.dart';
import '../../../../data/models/appearance_settings.dart';
import '../../../../state/launcher_icon_provider.dart';
import '../../../desktop/desktop_routes.dart';
import '../../../widgets/app_dialog.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/segmented_control.dart';
import '../../../widgets/preference_layout.dart';

/// The mode and accent controls share one adaptive alignment.
class AppearanceSection extends ConsumerWidget {
  const AppearanceSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(stringsProvider);
    final appearance = ref.watch(
      settingsControllerProvider.select(
        (settings) => (themeMode: settings.themeMode, accent: settings.accent),
      ),
    );
    final ctrl = ref.read(settingsControllerProvider.notifier);

    return Padding(
      padding: PreferenceLayout.padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PreferenceField(
            label: t.colorScheme,
            showStackedLabel: false,
            child: AnimatedSegmentedControl(
              options: [
                SegmentOption(t.system, icon: const Icon(AppIcons.sunMoon)),
                SegmentOption(t.light, icon: const Icon(AppIcons.sun)),
                SegmentOption(t.dark, icon: const Icon(AppIcons.moon)),
              ],
              selectedIndex: switch (appearance.themeMode) {
                AppThemeMode.system => 0,
                AppThemeMode.light => 1,
                AppThemeMode.dark => 2,
              },
              onChanged: (i) => ctrl.setThemeMode(switch (i) {
                1 => AppThemeMode.light,
                2 => AppThemeMode.dark,
                _ => AppThemeMode.system,
              }),
            ),
          ),
          const SizedBox(height: 22),
          PreferenceField(
            label: t.accentC,
            child: Center(
              child: AccentSwatches(
                selected: appearance.accent,
                onSelected: (color) {
                  if (color != appearance.accent) _choose(context, ref, color);
                },
                strings: t,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _choose(
    BuildContext context,
    WidgetRef ref,
    AppAccent color,
  ) async {
    if (!await ref.read(settingsControllerProvider.notifier).setAccent(color) ||
        !context.mounted ||
        desktopRoutes.restart == null) {
      return;
    }
    // The shell already reports a failed update. Only a user selection
    // should offer a restart, never startup reconciliation or a stale write.
    final refresh = await ref
        .read(launcherIconProvider.future)
        .onError((_, _) => false);
    if (!refresh ||
        !context.mounted ||
        ref.read(settingsControllerProvider).accent != color ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final t = ref.read(stringsProvider);
    final accepted = await showDecision(
      context,
      AppDialog(
        title: t.desktopIconTitle,
        symbol: const Icon(AppIcons.rotateCcw),
        labels: (cancel: t.hintLater, confirm: t.desktopRestart),
        content: Text(t.desktopIconInfo),
      ),
    );
    if (accepted && context.mounted) await desktopRoutes.restart?.call();
  }
}
