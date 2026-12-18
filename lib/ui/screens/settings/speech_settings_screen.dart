import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_icons.dart';
import '../../../state/settings_controller.dart';
import '../../../state/speech_preferences_controller.dart';
import '../../widgets/content_loading.dart';
import '../../widgets/load_failure.dart';
import '../../widgets/motion_transition.dart';
import '../../widgets/segmented_control.dart';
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
      list:
          _tab == SpeechTab.dictionary &&
              preferences.hasValue &&
              !preferences.hasError
          ? MotionPane.sliver(
              value: _tab,
              sliver: DictionarySettings(words: preferences.value!.words),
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
          value: _tab,
          child: preferences.when(
            skipLoadingOnRefresh: preferences.hasValue,
            skipLoadingOnReload: preferences.hasValue,
            loading: () =>
                ContentLoading(label: s.loading, shape: LoadingShape.settings),
            error: (_, _) => LoadFailure(
              message: s.speechReadFailed,
              icon: AppIcons.slidersHorizontal,
              strings: s,
              retry: () => ref.invalidate(speechPreferencesProvider),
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
