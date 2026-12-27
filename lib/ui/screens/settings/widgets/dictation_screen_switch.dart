import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/toast.dart';
import '../../../../state/settings_controller.dart';
import '../../../../state/speech_preferences_controller.dart';
import '../../../widgets/load_failure.dart';
import 'preference_switch.dart';

class DictationScreenSwitch extends ConsumerWidget {
  const DictationScreenSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final preference = ref.watch(speechPreferencesProvider);
    if (preference.hasError && !preference.isLoading) {
      return LoadFailure(
        message: strings.speechReadFailed,
        strings: strings,
        compact: true,
        retry: () => ref.invalidate(speechPreferencesProvider),
      );
    }
    return PreferenceSwitch(
      title: Text(strings.keepScreenOn),
      loadingLabel: strings.loading,
      value: preference.value?.keepScreenOn,
      onChanged: preference.isLoading
          ? null
          : (enabled) async {
              final saved = await ref
                  .read(speechPreferencesProvider.notifier)
                  .setKeepScreenOn(enabled);
              if (!saved && context.mounted) {
                showAppToast(strings.wordSaveError, isError: true);
              }
            },
    );
  }
}
