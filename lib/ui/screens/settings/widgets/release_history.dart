import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../data/models/app_release.dart';
import '../../../../state/app_version_provider.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/preference_layout.dart';
import 'release_notes.dart';
import 'settings_rows.dart';

class ReleaseHistory extends ConsumerWidget {
  const ReleaseHistory({super.key, required this.releases});

  final List<AppRelease> releases;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final installed = ref
        .watch(appVersionProvider)
        .asData
        ?.value
        .split('+')
        .first;
    final locale = MaterialLocalizations.of(context);
    final type = Theme.of(context).textTheme;
    final large = MediaQuery.textScalerOf(context).scale(16) > 21;
    return SettingsRows(
      children: [
        for (final release in releases.take(5))
          PreferenceTile(
            title: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              children: [
                Text(release.version, style: type.titleMedium),
                if (large) _status(release, installed, s, context),
              ],
            ),
            subtitle: Text(
              locale.formatCompactDate(release.published.toLocal()),
              style: type.bodySmall,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!large) _status(release, installed, s, context),
                const SizedBox(width: 10),
                const PreferenceIcon(AppIcons.chevronRight),
              ],
            ),
            onTap: () => showReleaseNotes(context, release),
          ),
        PreferenceTile(
          title: Text(
            s.updateMore,
            style: type.titleMedium?.copyWith(
              color: context.palette.accentDeep,
            ),
          ),
          trailing: PreferenceIcon(
            AppIcons.externalLink,
            color: context.palette.action,
          ),
          onTap: () => openReleasePage(
            Uri.parse('${AppRelease.repository}/releases'),
            s.updateLinkFailed,
          ),
        ),
      ],
    );
  }

  Widget _status(
    AppRelease release,
    String? installed,
    AppStrings s,
    BuildContext context,
  ) {
    if (release.version != installed && release != releases.first) {
      return const SizedBox.shrink();
    }
    return Text(
      release.version == installed ? s.updateInstalled : s.updateLatest,
      style: Theme.of(context).textTheme.labelMedium
          ?.copyWith(color: context.palette.accentDeep),
    );
  }
}
