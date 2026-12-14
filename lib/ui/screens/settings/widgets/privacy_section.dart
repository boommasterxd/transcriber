import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_palette.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/app_switch.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/privacy_policy_link.dart';
import '../../../widgets/surfaces.dart';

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
    return SurfaceCard(
      clip: true,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppSwitchTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 6,
              ),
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
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(strings.autoDelNote, style: type.bodySmall),
                      ),
                    )
                  : null,
            ),
            Divider(height: 1, indent: 16, color: context.palette.line),
            PrivacyPolicyLink(notice: strings.privacyStatement),
          ],
        ),
      ),
    );
  }
}
