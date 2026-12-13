import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../data/models/feature_tips.dart';
import '../../../../state/feature_tips_controller.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/content_loading.dart';
import '../../../widgets/load_failure.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/surfaces.dart';

String tipTitle(FeatureTip tip, AppStrings strings) => switch (tip) {
  FeatureTip.pill => strings.pillSection,
  FeatureTip.keyboard => strings.keyboardSection,
  FeatureTip.summary => strings.hintSummaryTitle,
  FeatureTip.dictionary => strings.dictionaryTitle,
  FeatureTip.cleanup => strings.cleanupTitle,
};

class FeatureTipSettings extends ConsumerWidget {
  const FeatureTipSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final state = ref.watch(featureTipsProvider);
    final tips = state.asData?.value;
    final controller = ref.read(featureTipsProvider.notifier);
    if (tips == null) {
      return SurfaceCard(
        child: state.hasError && !state.isLoading
            ? LoadFailure(
                message: strings.tipsReadFailed,
                retry: () => ref.invalidate(featureTipsProvider),
                strings: strings,
                compact: true,
              )
            : ContentLoading(label: strings.loading, shape: LoadingShape.row),
      );
    }
    return SurfaceCard(
      clip: true,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            SwitchListTile.adaptive(
              title: Text(strings.hintToggle),
              value: tips.enabled,
              onChanged: controller.toggle,
            ),
            MotionReveal(
              child: tips.enabled
                  ? Column(
                      children: [
                        const Divider(height: 1, indent: 16, endIndent: 16),
                        for (final tip in FeatureTip.values)
                          SwitchListTile.adaptive(
                            title: Text(
                              tipTitle(tip, strings),
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            value: !tips.hidden.contains(tip),
                            onChanged: (v) => controller.toggle(v, tip),
                          ),
                      ],
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
