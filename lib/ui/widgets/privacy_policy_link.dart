import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_palette.dart';
import '../../state/settings_controller.dart';
import 'app_bottom_sheet.dart';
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
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        minLeadingWidth: 20,
        horizontalTitleGap: 12,
        titleAlignment: ListTileTitleAlignment.top,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        leading: Icon(Icons.shield_outlined, size: 20, color: palette.muted),
        title: PolicyTitle(
          strings: strings,
          style: type.titleSmall!.copyWith(color: palette.body),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(notice, style: type.bodySmall),
        ),
        trailing: Icon(Icons.chevron_right_rounded, color: palette.muted),
        onTap: () {
          FocusScope.of(context).unfocus();
          showAppBottomSheet<void>(
            context,
            useSafeArea: true,
            builder: (_) => PrivacyPolicySheet(strings: strings),
          );
        },
      ),
    );
  }
}
