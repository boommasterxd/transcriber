import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/toast.dart';
import '../../../../state/settings_controller.dart';
import '../../../../state/update_controller.dart';
import '../../../widgets/load_failure.dart';
import '../../../widgets/motion.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/surfaces.dart';

class UpdateLaunchPreference extends ConsumerWidget {
  const UpdateLaunchPreference({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preference = ref.watch(updatePreferenceProvider);
    return SurfaceCard(
      clip: true,
      child: Material(
        type: MaterialType.transparency,
        child: MotionSize(
          child: MotionPane(
            value: preference.hasError,
            child: _control(context, ref, preference),
          ),
        ),
      ),
    );
  }

  Widget _control(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<bool> preference,
  ) {
    final s = ref.watch(stringsProvider);
    final type = Theme.of(context).textTheme;
    final value = preference.asData?.value;
    if (preference.hasError && !preference.isLoading) {
      return LoadFailure(
        message: s.updateReadFailed,
        strings: s,
        compact: true,
        retry: () => ref.invalidate(updatePreferenceProvider),
      );
    }
    const padding = EdgeInsets.symmetric(horizontal: 18, vertical: 6);
    final title = Text(s.updateOnLaunch, style: type.titleMedium);
    final subtitle = Text(s.updateOnLaunchHint, style: type.bodySmall);
    if (value == null) {
      return ListTile(
        contentPadding: padding,
        title: title,
        subtitle: subtitle,
        trailing: SizedBox(
          width: 52,
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: BusyDots(label: s.loading),
          ),
        ),
      );
    }
    return SwitchListTile.adaptive(
      contentPadding: padding,
      title: title,
      subtitle: subtitle,
      value: value,
      onChanged: (value) async {
        final ok = await ref
            .read(updatePreferenceProvider.notifier)
            .save(value);
        if (!ok && context.mounted) {
          showAppToast(s.updateSaveFailed, isError: true);
        }
      },
    );
  }
}
