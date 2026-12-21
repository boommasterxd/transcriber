import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/hover_icon.dart';
import '../../state/settings_controller.dart';
import 'app_bottom_sheet.dart';
import 'keyboard_action_target.dart';
import 'preference_layout.dart';
import 'privacy_policy_content.dart';
import 'privacy_policy_sheet.dart';

/// Keeps the data flow visible at the point where a provider is chosen.
class PrivacyPolicyLink extends ConsumerWidget {
  const PrivacyPolicyLink({super.key, required this.notice});

  final String notice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final palette = context.palette;
    final type = Theme.of(context).textTheme;
    return KeyboardActionTarget.row(
      radius: PreferenceLayout.radius,
      child: ListTile(
        titleAlignment: ListTileTitleAlignment.top,
        leading: MotionIcon(AppIcons.shield, size: 20, color: palette.muted),
        title: PolicyTitle(
          strings: strings,
          style: type.titleSmall!.copyWith(color: palette.body),
        ),
        subtitle: PreferenceLayout.caption(Text(notice, style: type.bodySmall)),
        trailing: const PreferenceIcon(AppIcons.chevronRight),
      ),
      onTap: () {
        FocusScope.of(context).unfocus();
        showAppBottomSheet<void>(
          context,
          useSafeArea: true,
          builder: (_) => PrivacyPolicySheet(strings: strings),
        );
      },
    );
  }
}
