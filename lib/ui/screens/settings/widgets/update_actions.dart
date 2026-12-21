import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/hover_icon.dart';
import '../../../../data/models/app_release.dart';
import '../../../../services/updates/github_releases.dart';
import '../../../../state/settings_controller.dart';
import '../../../../state/update_controller.dart';
import '../../../desktop/desktop_routes.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/hover_menu.dart';
import '../../../widgets/motion.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/reserved_space.dart';
import '../../../widgets/state_message.dart';
import 'release_notes.dart';

class UpdateActions extends ConsumerWidget {
  const UpdateActions({super.key, required this.loading});

  final bool loading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final current = ref.watch(updateProvider);
    final state = current.displayed;
    final failure = state.failure;
    return MotionSize(
      alignment: Alignment.topCenter,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: state.available ? 6 : 14),
          if (failure != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: InlineNotice(_message(s, failure)),
            ),
          if (state.available || state.transferring != null)
            _ReleaseHeading(s, state.transferring ?? state.latest),
          if (loading)
            Row(
              children: [
                const BusyDots(width: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.updateChecking,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            )
          // A failed check can be retried from the fixed header control.
          else if (failure == null || state.stage != UpdateStage.idle)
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

  Widget _action(UpdateView state, AppStrings s, UpdateController controller) =>
      switch (state.stage) {
        UpdateStage.idle => PillButton(
          label: s.updateCheck,
          onTap: controller.check,
          icon: AppIcons.refreshCw,
        ),
        UpdateStage.checking => PillButton.status(
          label: s.updateChecking,
          onTap: null,
        ),
        UpdateStage.listed => const _ReleaseAction(),
        UpdateStage.downloading ||
        UpdateStage.paused ||
        UpdateStage.verifying => _DownloadProgress(state),
        UpdateStage.saving ||
        UpdateStage.chooseLocation ||
        UpdateStage.saved ||
        UpdateStage.exported ||
        UpdateStage.ready => _Guide(state, s, controller),
        UpdateStage.installing => PillButton.status(
          label: s.desktopUpdating,
          onTap: null,
        ),
      };

  String _message(AppStrings s, UpdateFailure failure) => switch (failure) {
    UpdateFailure.network => s.updateOffline,
    UpdateFailure.rateLimit => s.updateLimited,
    UpdateFailure.invalid => s.updateInvalid,
    UpdateFailure.storage => s.updateStorage,
    UpdateFailure.downloads => s.updateDownloadsError,
    UpdateFailure.cancelled => s.updateCancelled,
    UpdateFailure.install => s.desktopUpdateError,
    UpdateFailure.downloadBlocked => s.updateDownloadBlocked,
  };
}

class _ReleaseHeading extends StatelessWidget {
  const _ReleaseHeading(this.strings, this.release);
  final AppStrings strings;
  final AppRelease release;

  @override
  Widget build(BuildContext context) {
    final s = strings;
    final version = release.version;
    final type = Theme.of(context).textTheme;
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
            onPressed: () => showReleaseNotes(context, release),
            iconAlignment: IconAlignment.end,
            style: AppButtons.inlineLink,
            label: Text(s.updateNotes),
            icon: const MotionIcon(AppIcons.chevronRight, size: 20),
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
          MotionIcon(
            AppIcons.circleCheck,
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
    if (isDesktop) {
      final link = release.desktopDownload;
      return PillButton(
        label: link == null
            ? s.updateGithub
            : '${s.updateDownload} · ${release.package.label}',
        icon: link == null ? AppIcons.externalLink : AppIcons.download,
        onTap: link == null
            ? () => openReleasePage(release.page, s.updateLinkFailed)
            : ref.read(updateProvider.notifier).download,
      );
    }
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
            icon: AppIcons.download,
            onTap: ref.read(updateProvider.notifier).download,
          ),
      ],
    );
  }
}

class _DownloadProgress extends ConsumerStatefulWidget {
  const _DownloadProgress(this.state);
  final UpdateView state;

  @override
  ConsumerState<_DownloadProgress> createState() => _DownloadProgressState();
}

class _DownloadProgressState extends ConsumerState<_DownloadProgress> {
  Timer? _timer;
  bool _showCheck = false;

  @override
  void initState() {
    super.initState();
    _syncCheck();
  }

  @override
  void didUpdateWidget(_DownloadProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state.stage != oldWidget.state.stage) _syncCheck();
  }

  void _syncCheck() {
    _timer?.cancel();
    _showCheck = false;
    if (widget.state.stage == UpdateStage.verifying) {
      // Only delay the indicator. A verified APK is actionable immediately.
      _timer = Timer(const Duration(milliseconds: 350), () {
        setState(() => _showCheck = true);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final state = widget.state;
    final verifying = state.stage == UpdateStage.verifying;
    final percent = verifying ? 100 : state.percent;
    final paused = state.stage == UpdateStage.paused;
    final label = paused ? s.updatePaused : s.updateDownloading;
    final style = Theme.of(context).textTheme.titleMedium;
    final progress = Text('$label · $percent %', style: style);
    final cancel = TextButton(
      onPressed: verifying ? null : ref.read(updateProvider.notifier).cancel,
      child: Text(s.cancel),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: isDesktop
                  ? progress
                  : ReservedSpace(
                      alignment: AlignmentDirectional.centerStart,
                      sample: Text('$label · 100 %', style: style),
                      child: progress,
                    ),
            ),
            if (_showCheck)
              ReservedSpace(sample: cancel, child: const BusyDots(width: 22))
            else
              cancel,
          ],
        ),
        TweenAnimationBuilder<double>(
          duration: AppTheme.motion(context, AppMotion.expand),
          curve: AppMotion.enter,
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
                  icon: AppIcons.download,
                )
              : _hint(context, s),
        ),
      ],
    );
  }

  Widget _hint(BuildContext context, AppStrings s) {
    final style = Theme.of(context).textTheme.bodySmall;
    final hint = Text(
      isDesktop ? s.desktopKeepOpen : s.updateBackground,
      style: style,
    );
    if (!_showCheck) return hint;
    return ReservedSpace(
      alignment: AlignmentDirectional.centerStart,
      sample: hint,
      child: Semantics(
        liveRegion: true,
        child: Text(s.updateVerifying, style: style),
      ),
    );
  }
}

class _Guide extends StatelessWidget {
  const _Guide(this.state, this.s, this.controller);
  final UpdateView state;
  final AppStrings s;
  final UpdateController controller;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final saving = state.stage == UpdateStage.saving;
    final guide = state.previous ?? state;
    final saved = guide.stage == UpdateStage.saved;
    final exported = guide.stage == UpdateStage.exported;
    final (title, label) = isDesktop
        ? (s.updateReady, s.updateInstall)
        : switch (guide.stage) {
            UpdateStage.saved => (s.updateInDownloads, s.updateOpenDownloads),
            UpdateStage.exported => (s.updateExported, s.updateSaveAgain),
            UpdateStage.chooseLocation => (s.updateVerified, s.updateChoose),
            _ => (s.updateVerified, s.updateSave),
          };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Row(
            children: [
              MotionIcon(
                AppIcons.badgeCheck,
                size: 20,
                color: context.palette.mintInk,
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: type.titleMedium)),
            ],
          ),
        ),
        const SizedBox(height: 7),
        if (guide.filename case final name?) Text(name, style: type.bodyMedium),
        Text(
          isDesktop
              ? s.desktopUpdateInfo
              : saved || exported
              ? s.updateManual
              : s.updateRestart,
          style: type.bodyMedium,
        ),
        const SizedBox(height: 16),
        if (saved)
          Row(
            children: [
              Expanded(child: _button(label, saved, saving)),
              const SizedBox(width: 8),
              _saveMenu(context, saving),
            ],
          )
        else if (exported)
          TextButton(
            onPressed: saving ? null : controller.saveApk,
            child: Text(saving ? s.updateSaving : label),
          )
        else
          _button(label, saved, saving),
      ],
    );
  }

  Widget _saveMenu(BuildContext context, bool saving) =>
      PopupMenuButton<String>(
        enabled: !saving,
        icon: const MotionIcon(AppIcons.ellipsis),
        iconColor: Theme.of(context).colorScheme.onSurfaceVariant,
        position: PopupMenuPosition.under,
        popUpAnimationStyle: AppTheme.overlayMotion(context),
        requestFocus: true,
        onSelected: (_) => controller.saveApk(),
        itemBuilder: (_) => [
          menuAction(
            'save',
            AppIcons.save,
            s.updateSaveAgain,
            context.palette.ink,
          ),
        ],
      );

  Widget _button(String label, bool saved, bool saving) {
    final button = PillButton(
      label: label,
      onTap: isDesktop
          ? () => desktopRoutes.installUpdate?.call()
          : saved
          ? controller.openDownloads
          : controller.saveApk,
      icon: isDesktop
          ? AppIcons.monitorDown
          : saved
          ? AppIcons.folder
          : AppIcons.save,
    );
    if (!saving) return button;
    return ReservedSpace(
      sample: ExcludeFocus(child: button),
      child: SizedBox(
        width: double.infinity,
        child: PillButton.status(label: s.updateSaving, onTap: null),
      ),
    );
  }
}
