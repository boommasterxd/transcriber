import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/feature_tips.dart';
import '../../../../data/models/speech_preferences.dart';
import '../../../../services/dictation/dictation_platform.dart';
import '../../../../state/feature_tips_controller.dart';
import '../../../../state/settings_controller.dart';
import '../../../../state/speech_preferences_controller.dart';
import '../../../keyboard/keyboard_status_loader.dart';
import '../../../navigation_routes.dart';
import '../../../widgets/motion_transition.dart';
import '../../settings/model_settings_screen.dart';
import '../../settings/settings_section_screen.dart';
import '../../settings/speech_settings_screen.dart';

/// Hold one suggestion stable until the user dismisses it or leaves the library.
class FeatureTipCard extends ConsumerStatefulWidget {
  const FeatureTipCard({super.key, required this.visible});

  final bool visible;

  @override
  ConsumerState<FeatureTipCard> createState() => _FeatureTipCardState();
}

class _FeatureTipCardState extends ConsumerState<FeatureTipCard> {
  FeatureTip? _shown;
  bool _closed = false;

  @override
  Widget build(BuildContext context) => MotionSize(
    child: widget.visible && !_closed ? _suggestion() : const SizedBox.shrink(),
  );

  Widget _suggestion() {
    final tips = ref.watch(featureTipsProvider).asData?.value;
    if (tips == null ||
        !tips.enabled ||
        (_shown == null && !tips.due(DateTime.now()))) {
      return const SizedBox.shrink();
    }
    final strings = ref.watch(stringsProvider);
    final speech = ref.watch(speechPreferencesProvider);
    final provider = ref.watch(
      settingsControllerProvider.select((s) => s.asrProvider),
    );
    final preferences = speech.asData?.value.forProvider(provider);
    final summary = ref.watch(
      settingsControllerProvider.select((s) => s.summarizeEnabled),
    );
    return KeyboardStatusLoader(
      platform: const KeyboardSettingsPlatform(),
      builder: (context, status, actions) {
        if ((status == null && !actions.failed) || speech.isLoading) {
          return const SizedBox.shrink();
        }
        final available = _availableTips(summary, status, preferences);
        final tip = _shown ?? tips.next(available);
        if (tip == null ||
            !available.contains(tip) ||
            tips.hidden.contains(tip)) {
          return const SizedBox.shrink();
        }
        if (_shown == null) _rememberTip(tip);
        return _Tip(
          tip: tip,
          strings: strings,
          onOpen: () => _open(tip),
          onHide: (permanent) {
            setState(() => _closed = true);
            if (permanent) {
              ref.read(featureTipsProvider.notifier).toggle(false, tip);
            }
          },
        );
      },
    );
  }

  void _rememberTip(FeatureTip tip) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.visible || _closed || _shown != null) return;
      _shown = tip;
      ref.read(featureTipsProvider.notifier).markShown(tip);
    });
  }

  Set<FeatureTip> _availableTips(
    bool summary,
    KeyboardStatus? status,
    SpeechPreferences? preferences,
  ) => {
    if (!summary) FeatureTip.summary,
    if (status?.enabled == false) FeatureTip.keyboard,
    if (status?.pill == false) FeatureTip.pill,
    if (preferences?.words.isEmpty == true) FeatureTip.dictionary,
    if (preferences?.recordings == CleanupMode.off ||
        preferences?.dictation == CleanupMode.off)
      FeatureTip.cleanup,
  };

  void _open(FeatureTip tip) {
    setState(() => _closed = true);
    final page = switch (tip) {
      FeatureTip.summary => const ModelSettingsScreen(),
      FeatureTip.dictionary => const SpeechSettingsScreen(
        initialTab: SpeechTab.dictionary,
      ),
      FeatureTip.cleanup => const SpeechSettingsScreen(),
      FeatureTip.pill => const SettingsSectionScreen(
        category: SettingsCategory.pill,
      ),
      FeatureTip.keyboard => const SettingsSectionScreen(
        category: SettingsCategory.keyboard,
      ),
    };
    Navigator.of(context).push<void>(fadeSlideRoute(page));
  }
}

class _Tip extends StatelessWidget {
  const _Tip({
    required this.tip,
    required this.strings,
    required this.onOpen,
    required this.onHide,
  });
  final FeatureTip tip;
  final AppStrings strings;
  final VoidCallback onOpen;
  final ValueChanged<bool> onHide;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final type = Theme.of(context).textTheme;
    final (icon, body) = switch (tip) {
      FeatureTip.pill => (Icons.mic_none_rounded, strings.hintPill),
      FeatureTip.keyboard => (Icons.keyboard_rounded, strings.hintKeyboard),
      FeatureTip.summary => (Icons.auto_awesome_rounded, strings.hintSummary),
      FeatureTip.dictionary => (
        Icons.menu_book_rounded,
        strings.hintDictionary,
      ),
      FeatureTip.cleanup => (Icons.spellcheck_rounded, strings.hintCleanup),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.gutter,
        10,
        AppTheme.gutter,
        8,
      ),
      child: Material(
        color: p.accentSoft,
        borderRadius: BorderRadius.circular(AppTheme.radiusCard),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 16, top: 4, right: 4),
              child: _TipHeader(
                title: strings.featureTipTitle(tip),
                icon: icon,
                strings: strings,
                onHide: onHide,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(body, style: type.bodyMedium),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
              child: TextButton.icon(
                onPressed: onOpen,
                style: TextButton.styleFrom(foregroundColor: p.accentDeep),
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.chevron_right_rounded, size: 19),
                label: Text(switch (tip) {
                  FeatureTip.dictionary => strings.dictionaryAction,
                  FeatureTip.cleanup => strings.cleanupAction,
                  _ => strings.hintSetup,
                }),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TipHeader extends StatelessWidget {
  const _TipHeader({
    required this.title,
    required this.icon,
    required this.strings,
    required this.onHide,
  });

  final String title;
  final IconData icon;
  final AppStrings strings;
  final ValueChanged<bool> onHide;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 8,
    children: [
      Icon(icon, color: context.palette.action, size: 21),
      Expanded(
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      ),
      PopupMenuButton<bool>(
        popUpAnimationStyle: MediaQuery.disableAnimationsOf(context)
            ? AnimationStyle.noAnimation
            : null,
        tooltip: strings.hintMenu,
        icon: const Icon(Icons.more_horiz_rounded),
        onSelected: onHide,
        itemBuilder: (_) => [
          PopupMenuItem(value: false, child: Text(strings.hintLater)),
          PopupMenuItem(value: true, child: Text(strings.hintNever)),
        ],
      ),
    ],
  );
}
