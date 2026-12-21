import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/hover_icon.dart';
import '../../../../data/models/app_accent.dart';
import '../../../../data/models/appearance_settings.dart';
import '../../../../state/launcher_icon_provider.dart';
import '../../../desktop/desktop_routes.dart';
import '../../../widgets/app_dialog.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/segmented_control.dart';
import '../../../widgets/preference_layout.dart';
import '../../../widgets/surfaces.dart';
import '../../../widgets/voice_ribbon.dart';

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

    return SurfaceCard(
      highlighted: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppTheme.cardInset,
        children: [
          _AppearancePreview(
            accent: appearance.accent,
            name: t.appName,
            color: t.accentName(appearance.accent),
          ),
          PreferenceField(
            label: t.colorScheme,
            showStackedLabel: false,
            child: AnimatedSegmentedControl(
              options: [
                SegmentOption(
                  t.system,
                  icon: const MotionIcon(AppIcons.sunMoon),
                ),
                SegmentOption(t.light, icon: const MotionIcon(AppIcons.sun)),
                SegmentOption(t.dark, icon: const MotionIcon(AppIcons.moon)),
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
        symbol: const MotionIcon(AppIcons.rotateCcw),
        labels: (cancel: t.hintLater, confirm: t.desktopRestart),
        content: Text(t.desktopIconInfo),
      ),
    );
    if (accepted && context.mounted) await desktopRoutes.restart?.call();
  }
}

/// A static example that follows the selected accent and theme.
class _AppearancePreview extends StatelessWidget {
  const _AppearancePreview({
    required this.accent,
    required this.name,
    required this.color,
  });

  final AppAccent accent;
  final String name;
  final String color;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, bounds) {
          // Keep the label readable when accessibility text is enlarged.
          final labelWidth = MediaQuery.textScalerOf(context).scale(16) * 7;
          final showWave = bounds.maxWidth >= 68 + 2 * labelWidth;
          return Row(
            children: [
              Image.asset(
                'assets/images/launcher/${accent.id}.png',
                width: 56,
                height: 56,
                gaplessPlayback: true,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: type.titleMedium),
                    Text(color, style: type.bodySmall),
                  ],
                ),
              ),
              if (showWave) const Flexible(child: VoiceRibbon(height: 48)),
            ],
          );
        },
      ),
    );
  }
}
