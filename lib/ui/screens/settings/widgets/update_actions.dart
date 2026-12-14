import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/app_release.dart';
import '../../../../services/updates/github_releases.dart';
import '../../../../state/settings_controller.dart';
import '../../../../state/update_controller.dart';
import '../../../widgets/state_message.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/reserved_space.dart';
import 'release_notes.dart';

class UpdateActions extends ConsumerWidget {
  const UpdateActions({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final current = ref.watch(updateProvider);
    final state = current.displayed;
    final failure = state.failure;
    // Make room for a release heading and its action on the first frame.
    // Longer notices and large type remain free to grow.
    return ReservedSpace(
      sample: _footprint(s),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 6),
          if (failure != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: InlineNotice(_message(s, failure)),
            ),
          if (state.available || state.transferring != null)
            _ReleaseHeading(s, state.transferring ?? state.latest),
          // A failed check can be retried from the fixed header control.
          if (failure == null || state.stage != UpdateStage.idle)
            ExcludeFocus(
              excluding: current.refreshing,
              child: IgnorePointer(
                ignoring: current.refreshing,
                child: _action(state, s, ref.read(updateProvider.notifier)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _footprint(AppStrings strings) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 6),
      _ReleaseHeading(strings, null),
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppTheme.actionHeight),
        child: InlineNotice(strings.updateMissing, info: true),
      ),
    ],
  );

  Widget _action(
    UpdateView state,
    AppStrings s,
    UpdateController controller,
  ) => switch (state.stage) {
    UpdateStage.idle => PillButton(
      label: s.updateCheck,
      onTap: controller.check,
      icon: Icons.refresh_rounded,
    ),
    UpdateStage.checking => PillButton.status(
      label: s.updateChecking,
      onTap: null,
    ),
    UpdateStage.listed => const _ReleaseAction(),
    UpdateStage.downloading || UpdateStage.paused => _DownloadProgress(state),
    UpdateStage.verifying => PillButton.status(
      label: s.updateVerifying,
      onTap: null,
    ),
    UpdateStage.permission => _Guide(
      permission: true,
      onTap: controller.openSourceSettings,
    ),
    UpdateStage.ready => _Guide(permission: false, onTap: controller.install),
    UpdateStage.installing => PillButton.status(
      label: s.updateConfirm,
      onTap: null,
    ),
  };

  String _message(AppStrings s, UpdateFailure failure) => switch (failure) {
    UpdateFailure.network => s.updateOffline,
    UpdateFailure.rateLimit => s.updateLimited,
    UpdateFailure.invalid => s.updateInvalid,
    UpdateFailure.storage => s.updateStorage,
    UpdateFailure.blocked => s.updateBlocked,
    UpdateFailure.cancelled => s.updateCancelled,
    UpdateFailure.install => s.updateFailed,
    UpdateFailure.downloadBlocked => s.updateDownloadBlocked,
  };
}

class _ReleaseHeading extends StatelessWidget {
  const _ReleaseHeading(this.strings, this.release);
  final AppStrings strings;
  final AppRelease? release;

  @override
  Widget build(BuildContext context) {
    final s = strings;
    final item = release;
    final version = item?.version ?? '0.0.0';
    final type = Theme.of(context).textTheme;
    final color = context.palette.accentDeep;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text(
            s.updateProgress(version),
            semanticsLabel: s.updateAvailable(version),
            style: type.titleMedium,
          ),
          TextButton.icon(
            onPressed: item == null
                ? null
                : () => showReleaseNotes(context, item),
            iconAlignment: IconAlignment.end,
            style: TextButton.styleFrom(
              foregroundColor: color,
              padding: const EdgeInsetsDirectional.only(start: 6),
            ),
            label: Text(s.updateNotes),
            icon: const Icon(Icons.chevron_right_rounded, size: 20),
          ),
        ],
      ),
    );
  }
}

class _ReleaseAction extends ConsumerWidget {
  const _ReleaseAction();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final state = ref.watch(updateProvider.select((v) => v.displayed));
    final type = Theme.of(context).textTheme;
    if (!state.available) {
      return Row(
        children: [
          Icon(
            Icons.check_circle_rounded,
            color: context.palette.mintInk,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(s.updateCurrent, style: type.titleMedium)),
        ],
      );
    }
    final support = ref.watch(updateSupportProvider);
    final release = state.latest;
    final mb = (release.bytes / 1000000).ceil();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (release.bytes == 0)
          InlineNotice(s.updateMissing, info: true)
        else if (support.isLoading)
          PillButton.status(label: s.updateChecking, onTap: null)
        else if (support.asData?.value != true)
          InlineNotice(s.updateUnsupported, info: true)
        else
          PillButton(
            label: '${s.updateDownload} · $mb MB',
            icon: Icons.download_rounded,
            onTap: ref.read(updateProvider.notifier).download,
          ),
      ],
    );
  }
}

class _DownloadProgress extends ConsumerWidget {
  const _DownloadProgress(this.state);
  final UpdateView state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final percent = state.percent;
    final paused = state.stage == UpdateStage.paused;
    final label = paused ? s.updatePaused : s.updateDownloading;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '$label · $percent %',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            TextButton(
              onPressed: ref.read(updateProvider.notifier).cancel,
              child: Text(s.cancel),
            ),
          ],
        ),
        TweenAnimationBuilder<double>(
          duration: AppTheme.motion(context, 380),
          curve: Curves.easeOutCubic,
          tween: Tween(end: percent / 100),
          builder: (_, progress, _) => LinearProgressIndicator(
            value: progress,
            minHeight: 7,
            borderRadius: BorderRadius.circular(8),
            semanticsLabel: label,
            semanticsValue: '$percent %',
          ),
        ),
        const SizedBox(height: 12),
        MotionPane(
          value: paused,
          child: paused
              ? PillButton(
                  label: s.updateResume,
                  onTap: ref.read(updateProvider.notifier).download,
                  icon: Icons.download_rounded,
                )
              : Text(
                  s.updateBackground,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
        ),
      ],
    );
  }
}

class _Guide extends ConsumerWidget {
  const _Guide({required this.permission, required this.onTap});
  final bool permission;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final type = Theme.of(context).textTheme;
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              permission ? Icons.security_rounded : Icons.verified_rounded,
              size: 20,
              color: permission ? p.action : p.mintInk,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                permission ? s.updateSource : s.updateReady,
                style: type.titleMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        Text(
          permission ? s.updateSourceHint : s.updateRestart,
          style: type.bodyMedium,
        ),
        const SizedBox(height: 16),
        PillButton(
          label: permission ? s.updateSourceOpen : s.updateInstall,
          onTap: onTap,
          icon: permission
              ? Icons.settings_outlined
              : Icons.system_update_rounded,
        ),
      ],
    );
  }
}
