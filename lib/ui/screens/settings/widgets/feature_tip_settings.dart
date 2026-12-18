import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/edition.dart';
import '../../../../core/platform.dart';
import '../../../../data/models/feature_tips.dart';
import '../../../../state/feature_tips_controller.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/app_switch.dart';
import '../../../widgets/load_failure.dart';
import '../../../widgets/preference_layout.dart';
import 'preference_switch.dart';
import 'settings_rows.dart';

class FeatureTipSettings extends ConsumerWidget {
  const FeatureTipSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final state = ref.watch(featureTipsProvider);
    final tips = state.value;
    final controller = ref.read(featureTipsProvider.notifier);
    if (state.hasError && !state.isLoading) {
      return PreferenceLayout(
        child: LoadFailure(
          message: strings.tipsReadFailed,
          retry: () => ref.invalidate(featureTipsProvider),
          strings: strings,
          compact: true,
        ),
      );
    }
    return SettingsRows(
      header: PreferenceSwitch(
        title: Text(strings.hintToggle),
        value: tips?.enabled,
        loadingLabel: strings.loading,
        onChanged: state.isLoading ? null : controller.toggle,
      ),
      children: [
        if (tips != null && tips.enabled)
          for (final tip in FeatureTip.values.where(_supported))
            AppSwitchTile(
              title: Text(
                strings.featureTipTitle(tip),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              value: !tips.hidden.contains(tip),
              onChanged: state.isLoading
                  ? null
                  : (v) => controller.toggle(v, tip),
            ),
      ],
    );
  }

  bool _supported(FeatureTip tip) => switch (tip) {
    FeatureTip.keyboard => !isDesktop,
    FeatureTip.pill => !isDesktop && !standardEdition,
    _ => true,
  };
}
