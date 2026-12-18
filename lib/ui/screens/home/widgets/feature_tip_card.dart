import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/edition.dart';
import '../../../../core/platform.dart';
import '../../../../data/models/feature_tips.dart';
import '../../../../data/models/speech_preferences.dart';
import '../../../../services/dictation/dictation_platform.dart';
import '../../../../state/feature_tips_controller.dart';
import '../../../../state/settings_controller.dart';
import '../../../../state/speech_preferences_controller.dart';
import '../../../keyboard/keyboard_status_loader.dart';
import '../../../navigation_routes.dart';
import '../../settings/model_settings_screen.dart';
import '../../settings/settings_section_screen.dart';
import '../../settings/speech_settings_screen.dart';
import 'feature_tip_deck.dart';

/// Record one weekly impression. Browsing the deck does not rotate it again.
class FeatureTipCard extends ConsumerStatefulWidget {
  const FeatureTipCard({
    super.key,
    required this.visible,
    required this.bottom,
  });

  final bool visible;
  final double bottom;

  @override
  ConsumerState<FeatureTipCard> createState() => _FeatureTipCardState();
}

class _FeatureTipCardState extends ConsumerState<FeatureTipCard> {
  FeatureTip? _first;
  FeatureTip? _selected;
  bool _closed = false;

  @override
  Widget build(BuildContext context) {
    if (!widget.visible || _closed) return const SizedBox.shrink();
    return _suggestion() ?? const SizedBox.shrink();
  }

  Widget? _suggestion() {
    final tips = ref.watch(featureTipsProvider).asData?.value;
    if (tips == null ||
        !tips.enabled ||
        (_first == null && !tips.due(DateTime.now()))) {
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
    Widget deck(KeyboardStatus? status) {
      if (speech.isLoading) return const SizedBox.shrink();
      final available = _availableTips(summary, status, preferences)
        ..removeAll(tips.hidden);
      final first = _first ?? tips.next(available);
      if (first == null || available.isEmpty) return const SizedBox.shrink();
      if (_first == null) _rememberTip(first);
      final ordered = [
        ...FeatureTip.values.skip(first.index).where(available.contains),
        ...FeatureTip.values.take(first.index).where(available.contains),
      ];
      return Padding(
        // The dock clearance includes a fade for scrolling transcript rows.
        // A stationary card needs only the space above the dock itself.
        padding: EdgeInsets.only(
          bottom: (widget.bottom - 28).clamp(0, double.infinity),
        ),
        child: FeatureTipDeck(
          key: ValueKey(ordered.join(',')),
          strings: strings,
          tips: ordered,
          initial: _selected,
          actions: (
            select: (tip) => _selected = tip,
            open: _open,
            hide: (tip, permanent) => _hide(ordered, tip, permanent),
          ),
        ),
      );
    }

    final needsKeyboardStatus =
        !tips.hidden.contains(FeatureTip.keyboard) ||
        (!standardEdition && !tips.hidden.contains(FeatureTip.pill));
    if (isDesktop || !needsKeyboardStatus) return deck(null);
    return KeyboardStatusLoader(
      platform: const KeyboardSettingsPlatform(),
      builder: (_, status, actions) => status == null && !actions.failed
          ? const SizedBox.shrink()
          : deck(status),
    );
  }

  void _rememberTip(FeatureTip tip) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !widget.visible ||
          _closed ||
          _first != null ||
          ModalRoute.isCurrentOf(context) == false) {
        return;
      }
      _first = tip;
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
    if (!standardEdition && status?.pill == false) FeatureTip.pill,
    if (preferences?.words.isEmpty == true) FeatureTip.dictionary,
    if (preferences?.recordings == CleanupMode.off ||
        preferences?.dictation == CleanupMode.off)
      FeatureTip.cleanup,
  };

  void _hide(List<FeatureTip> tips, FeatureTip tip, bool permanent) {
    if (!mounted) return;
    if (permanent) {
      _selected = tips[(tips.indexOf(tip) + 1) % tips.length];
      ref.read(featureTipsProvider.notifier).toggle(false, tip);
    } else {
      setState(() => _closed = true);
    }
  }

  void _open(FeatureTip tip) {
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
    openSettingsRoute(context, initialPage: page);
  }
}
