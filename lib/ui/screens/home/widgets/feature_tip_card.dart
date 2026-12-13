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
import '../../settings/widgets/feature_tip_settings.dart';

/// Hold one suggestion stable until the user dismisses it or leaves the library.
class FeatureTipCard extends ConsumerStatefulWidget {
  const FeatureTipCard({super.key});

  @override
  ConsumerState<FeatureTipCard> createState() => _FeatureTipCardState();
}

class _FeatureTipCardState extends ConsumerState<FeatureTipCard> {
  FeatureTip? _shown;
  bool _closed = false;

  @override
  Widget build(BuildContext context) => MotionReveal(child: _suggestion());

  Widget? _suggestion() {
    final tips = ref.watch(featureTipsProvider).asData?.value;
    if (_closed ||
        tips == null ||
        !tips.enabled ||
        (_shown == null && !tips.due(DateTime.now()))) {
      return null;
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
        if (_shown == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || _closed || _shown != null) return;
            _shown = tip;
            ref.read(featureTipsProvider.notifier).markShown(tip);
          });
        }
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
    Navigator.of(context).push<void>(fadeSlideRoute(context, page));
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
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
      child: Material(
        color: p.accentSoft,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 16, top: 4, right: 4),
                child: Row(
                  children: [
                    Icon(icon, color: p.action, size: 21),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tipTitle(tip, strings),
                        style: type.titleMedium,
                      ),
                    ),
                    PopupMenuButton<bool>(
                      popUpAnimationStyle: AppTheme.overlayMotion(context),
                      tooltip: strings.hintMenu,
                      icon: const Icon(Icons.more_horiz_rounded),
                      onSelected: onHide,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: false,
                          child: Text(strings.hintLater),
                        ),
                        PopupMenuItem(
                          value: true,
                          child: Text(strings.hintNever),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 17),
                child: Text(body, style: type.bodyMedium),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(17, 12, 16, 15),
                child: Row(
                  children: [
                    Flexible(
                      child: Text(switch (tip) {
                        FeatureTip.dictionary => strings.dictionaryAction,
                        FeatureTip.cleanup => strings.cleanupAction,
                        _ => strings.hintSetup,
                      }, style: type.labelLarge?.copyWith(color: p.accentDeep)),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 19,
                      color: p.accentDeep,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
