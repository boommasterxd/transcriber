import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../state/settings_controller.dart';
import '../../../widgets/app_switch.dart';
import '../../../widgets/preference_layout.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/privacy_policy_link.dart';
import 'reset_data_tile.dart';
import 'settings_rows.dart';

/// Retention applies only to working copies owned by the app.
class PrivacySection extends ConsumerWidget {
  const PrivacySection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final type = Theme.of(context).textTheme;
    final autoDelete = ref.watch(
      settingsControllerProvider.select((s) => s.autoDeleteAudio),
    );
    return SettingsRows(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppSwitchTile(
              title: Text(strings.autoDel, style: type.titleMedium),
              subtitle: Text(strings.autoDelSub, style: type.bodySmall),
              value: autoDelete,
              onChanged: ref
                  .read(settingsControllerProvider.notifier)
                  .setAutoDelete,
            ),
            MotionReveal(
              child: autoDelete
                  ? Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: PreferenceLayout.inset,
                      ).copyWith(bottom: 14),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(strings.autoDelNote, style: type.bodySmall),
                      ),
                    )
                  : null,
            ),
          ],
        ),
        PrivacyPolicyLink(notice: strings.privacyStatement),
        ResetDataTile(strings: strings),
      ],
    );
  }
}
