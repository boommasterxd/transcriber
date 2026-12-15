import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../data/models/app_release.dart';
import '../../../../state/app_version_provider.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/surfaces.dart';
import 'release_notes.dart';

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
    return SurfaceCard(
      clip: true,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            for (final release in releases.take(5)) ...[
              ListTile(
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
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 22,
                      color: context.palette.muted,
                    ),
                  ],
                ),
                onTap: () => showReleaseNotes(context, release),
              ),
              Divider(height: 1, indent: 16, color: context.palette.line),
            ],
            ListTile(
              title: Text(
                s.updateMore,
                style: type.titleMedium?.copyWith(
                  color: context.palette.accentDeep,
                ),
              ),
              trailing: Icon(
                Icons.open_in_new_rounded,
                color: context.palette.action,
                size: 20,
              ),
              onTap: () => openReleasePage(
                Uri.parse('${AppRelease.repository}/releases'),
                s.updateLinkFailed,
              ),
            ),
          ],
        ),
      ),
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
