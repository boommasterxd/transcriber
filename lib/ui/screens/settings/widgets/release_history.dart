import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../data/models/app_release.dart';
import '../../../../state/app_version_provider.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/preference_layout.dart';
import '../../../widgets/surfaces.dart';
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
    return SurfaceCard.sliver(
      context,
      padding: PreferenceLayout.cardPadding,
      slivers: [
        // Keep Tab and Shift+Tab in the lazy list until its actual boundary.
        FocusTraversalGroup(
          child: SliverList.builder(
            itemCount: releases.length,
            itemBuilder: (context, index) {
              final release = releases[index];
              final status = release.version == installed
                  ? s.updateInstalled
                  : index == 0
                  ? s.updateLatest
                  : null;
              // Estimate scroll extent from complete rows, including dividers.
              return PreferenceLayout(
                key: ValueKey(release.version),
                child: Column(
                  children: [
                    _version(context, release, status),
                    const SettingsDivider(),
                  ],
                ),
              );
            },
          ),
        ),
        SliverToBoxAdapter(
          child: PreferenceLayout(child: _allVersions(context, s)),
        ),
      ],
    );
  }

  Widget _version(BuildContext context, AppRelease release, String? status) {
    final locale = MaterialLocalizations.of(context);
    final type = Theme.of(context).textTheme;
    final large = MediaQuery.textScalerOf(context).scale(16) > 21;
    final label = status == null
        ? null
        : Text(
            status,
            style: type.labelMedium?.copyWith(
              color: context.palette.accentDeep,
            ),
          );
    return PreferenceTile(
      title: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        children: [
          Text(release.version, style: type.titleMedium),
          if (large && label != null) label,
        ],
      ),
      subtitle: Text(
        locale.formatCompactDate(release.published.toLocal()),
        style: type.bodySmall,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          if (!large && label != null) label,
          const PreferenceIcon(AppIcons.chevronRight),
        ],
      ),
      onTap: () => showReleaseNotes(context, release),
    );
  }

  Widget _allVersions(BuildContext context, AppStrings s) => PreferenceTile(
    title: Text(
      s.updateMore,
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(color: context.palette.accentDeep),
    ),
    trailing: PreferenceIcon(
      AppIcons.externalLink,
      color: context.palette.action,
    ),
    onTap: () => openReleasePage(
      Uri.parse('${AppRelease.repository}/releases'),
      s.updateLinkFailed,
    ),
  );
}
