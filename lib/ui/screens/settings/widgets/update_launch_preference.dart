import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/toast.dart';
import '../../../../state/settings_controller.dart';
import '../../../../state/update_controller.dart';
import '../../../widgets/load_failure.dart';
import '../../../widgets/preference_layout.dart';
import 'preference_switch.dart';

class UpdateLaunchPreference extends ConsumerWidget {
  const UpdateLaunchPreference({this.grouped = false, super.key});

  final bool grouped;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preference = ref.watch(updatePreferenceProvider);
    final s = ref.watch(stringsProvider);
    if (preference.hasError && !preference.isLoading) {
      return LoadFailure(
        message: s.updateReadFailed,
        strings: s,
        compact: true,
        retry: () => ref.invalidate(updatePreferenceProvider),
      );
    }
    final type = Theme.of(context).textTheme;
    final control = PreferenceSwitch(
      title: Text(s.updateOnLaunch, style: grouped ? null : type.titleMedium),
      subtitle: Text(s.updateOnLaunchHint, style: type.bodySmall),
      loadingLabel: s.loading,
      value: preference.value,
      onChanged: preference.isLoading
          ? null
          : (value) async {
              final ok = await ref
                  .read(updatePreferenceProvider.notifier)
                  .save(value);
              if (!ok && context.mounted) {
                showAppToast(s.updateSaveFailed, isError: true);
              }
            },
    );
    return grouped ? control : PreferenceLayout.card(child: control);
  }
}
