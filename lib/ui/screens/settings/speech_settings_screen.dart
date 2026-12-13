import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../state/settings_controller.dart';
import '../../../state/speech_preferences_controller.dart';
import '../../widgets/content_loading.dart';
import '../../widgets/motion_transition.dart';
import '../../widgets/segmented_control.dart';
import '../../widgets/state_message.dart';
import 'widgets/cleanup_settings.dart';
import 'widgets/dictionary_settings.dart';
import 'widgets/settings_page.dart';

enum SpeechTab { cleanup, dictionary }

class SpeechSettingsScreen extends ConsumerStatefulWidget {
  const SpeechSettingsScreen({super.key, this.initialTab = SpeechTab.cleanup});
  final SpeechTab initialTab;

  @override
  ConsumerState<SpeechSettingsScreen> createState() =>
      _SpeechSettingsScreenState();
}

class _SpeechSettingsScreenState extends ConsumerState<SpeechSettingsScreen> {
  late SpeechTab _tab = widget.initialTab;

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final preferences = ref.watch(speechPreferencesProvider);
    return SettingsPage(
      title: s.speechTitle,
      list: _tab == SpeechTab.dictionary && preferences.hasValue
          ? MotionPane.sliver(
              value: _tab,
              sliver: DictionarySettings(words: preferences.requireValue.words),
            )
          : null,
      children: [
        AnimatedSegmentedControl(
          options: [
            SegmentOption(s.cleanupTab),
            SegmentOption(s.dictionaryTitle),
          ],
          selectedIndex: _tab.index,
          onChanged: (index) {
            FocusScope.of(context).unfocus();
            setState(() => _tab = SpeechTab.values[index]);
          },
        ),
        const SizedBox(height: 20),
        MotionPane(
          value: (
            _tab,
            preferences.hasValue,
            preferences.hasError,
            preferences.isLoading,
          ),
          child: preferences.when(
            skipLoadingOnRefresh: preferences.hasValue,
            loading: () =>
                ContentLoading(label: s.loading, shape: LoadingShape.settings),
            error: (_, _) => StateMessage(
              title: s.speechReadFailed,
              icon: Icons.tune_rounded,
              action: StateAction(
                label: s.retry,
                onPressed: () => ref.invalidate(speechPreferencesProvider),
              ),
            ),
            data: (value) => switch (_tab) {
              SpeechTab.cleanup => CleanupSettings(value: value),
              SpeechTab.dictionary => const SizedBox.shrink(),
            },
          ),
        ),
      ],
    );
  }
}
