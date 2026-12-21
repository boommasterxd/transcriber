import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/platform.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/hover_icon.dart';
import '../../../state/app_version_provider.dart';
import '../../../state/settings_controller.dart';
import '../../../state/update_controller.dart';
import '../../widgets/content_loading.dart';
import '../../widgets/motion.dart';
import '../../widgets/reserved_space.dart';
import '../../widgets/surfaces.dart';
import '../../widgets/preference_layout.dart';
import 'widgets/release_history.dart';
import 'widgets/settings_page.dart';
import 'widgets/update_actions.dart';
import 'widgets/update_launch_preference.dart';

class UpdatesScreen extends ConsumerStatefulWidget {
  const UpdatesScreen({super.key});

  @override
  ConsumerState<UpdatesScreen> createState() => _UpdatesScreenState();
}

class _UpdatesScreenState extends ConsumerState<UpdatesScreen>
    with WidgetsBindingObserver {
  Timer? _progress;
  bool _opening = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual(
      updateProvider.select((v) => v.stage),
      (_, stage) => _track(stage),
      fireImmediately: true,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await ref.read(updateProvider.notifier).onOpen();
      if (mounted) setState(() => _opening = false);
    });
  }

  @override
  void dispose() {
    _progress?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _track(ref.read(updateProvider).stage);
      unawaited(ref.read(updateProvider.notifier).refreshTransfer());
    } else {
      _progress?.cancel();
    }
  }

  void _track(UpdateStage stage) {
    _progress?.cancel();
    if (isDesktop ||
        stage != UpdateStage.downloading ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    _progress = Timer.periodic(const Duration(milliseconds: 600), (_) {
      unawaited(ref.read(updateProvider.notifier).refreshTransfer());
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final (releases, stage, failed) = ref.watch(
      updateProvider.select((v) => (v.history, v.stage, v.failure != null)),
    );
    final automatic = ref.watch(
      updatePreferenceProvider.select((value) => value.value),
    );
    final loading =
        releases.isEmpty &&
        (stage == UpdateStage.checking ||
            (_opening &&
                automatic != false &&
                stage == UpdateStage.idle &&
                !failed));
    return SettingsPage(
      title: s.updates,
      list: loading
          ? SliverFillRemaining(
              hasScrollBody: false,
              child: ExcludeSemantics(
                child: ContentLoading(
                  label: s.updateChecking,
                  shape: LoadingShape.releases,
                ),
              ),
            )
          : ReleaseHistory(releases: releases),
      children: [
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _InstalledVersion(),
              UpdateActions(loading: loading),
            ],
          ),
        ),
        SizedBox(height: AppTheme.cardGap),
        const UpdateLaunchPreference(),
        PreferenceHeading(s.updateHistory),
      ],
    );
  }
}

class _InstalledVersion extends ConsumerWidget {
  const _InstalledVersion();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final version = ref.watch(appVersionProvider);
    final accent = ref.watch(
      settingsControllerProvider.select((v) => v.accent),
    );
    final type = Theme.of(context).textTheme;
    final (showRefresh, refreshing) = ref.watch(
      updateProvider.select(
        (v) => (
          !v.displayed.busy &&
              (v.displayed.releases.isNotEmpty || v.displayed.failure != null),
          v.refreshing,
        ),
      ),
    );
    final logo = Image.asset(
      'assets/images/launcher/${accent.id}.png',
      width: 54,
      height: 54,
      excludeFromSemantics: true,
    );
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.appName, style: type.titleLarge),
        version.when(
          data: (value) => Text(
            '${s.updateInstalled} · ${value.split('+').first}',
            style: type.bodySmall,
          ),
          loading: () => ReservedSpace(
            alignment: AlignmentDirectional.centerStart,
            sample: Text('${s.updateInstalled} · 0.0.0', style: type.bodySmall),
            child: BusyDots(width: 20, label: s.loading),
          ),
          error: (_, _) => Text(s.versionUnavailable, style: type.bodySmall),
        ),
      ],
    );
    final refresh = showRefresh
        ? IconButton(
            tooltip: refreshing ? null : s.updateCheck,
            onPressed: refreshing
                ? null
                : ref.read(updateProvider.notifier).check,
            icon: refreshing
                ? SizedBox.square(
                    dimension: 24,
                    child: Center(
                      child: BusyDots(width: 22, label: s.updateChecking),
                    ),
                  )
                : MotionIcon(AppIcons.refreshCw, color: context.palette.action),
          )
        : SizedBox.square(dimension: AppTheme.controlExtent);
    return LayoutBuilder(
      builder: (context, bounds) {
        final labelWidth = MediaQuery.textScalerOf(context).scale(22) * 6;
        if (bounds.maxWidth < labelWidth + 116) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [logo, const Spacer(), refresh]),
              const SizedBox(height: 10),
              info,
            ],
          );
        }
        return Row(
          children: [
            logo,
            const SizedBox(width: 14),
            Expanded(child: info),
            refresh,
          ],
        );
      },
    );
  }
}
