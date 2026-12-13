import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_palette.dart';
import '../../../state/app_version_provider.dart';
import '../../../state/settings_controller.dart';
import '../../../state/update_controller.dart';
import '../../widgets/motion.dart';
import '../../widgets/motion_transition.dart';
import '../../widgets/surfaces.dart';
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual(
      updateProvider.select((v) => v.stage),
      (_, stage) => _track(stage),
      fireImmediately: true,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(ref.read(updateProvider.notifier).refreshAccess());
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
      unawaited(ref.read(updateProvider.notifier).refreshAccess());
    } else {
      _progress?.cancel();
    }
  }

  void _track(UpdateStage stage) {
    _progress?.cancel();
    if (stage != UpdateStage.downloading ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    _progress = Timer.periodic(const Duration(milliseconds: 600), (_) {
      unawaited(ref.read(updateProvider.notifier).refreshAccess());
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final releases = ref.watch(updateProvider.select((v) => v.releases));
    return SettingsPage(
      title: s.updates,
      children: [
        const SurfaceCard(
          padding: EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MotionSize(child: _InstalledVersion()),
              MotionSize(child: UpdateActions()),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const UpdateLaunchPreference(),
        SectionLabel(s.updateHistory),
        MotionSize(child: ReleaseHistory(releases: releases)),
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
    final canRefresh = ref.watch(
      updateProvider.select((v) => !v.busy && v.releases.isNotEmpty),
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
        MotionSwap(
          alignment: Alignment.centerLeft,
          value: (version.isLoading, version.hasError),
          child: version.when(
            data: (value) => Text(
              '${s.updateInstalled} · ${value.split('+').first}',
              style: type.bodySmall,
            ),
            loading: () => BusyDots(width: 20, label: s.loading),
            error: (_, _) => Text(s.versionUnavailable, style: type.bodySmall),
          ),
        ),
      ],
    );
    final refresh = canRefresh
        ? IconButton(
            tooltip: s.updateCheck,
            onPressed: ref.read(updateProvider.notifier).check,
            icon: Icon(Icons.refresh_rounded, color: context.palette.action),
          )
        : const SizedBox.shrink();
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
