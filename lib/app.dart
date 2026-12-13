import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'core/toast.dart';
import 'state/notes_controller.dart';
import 'state/settings_controller.dart';
import 'state/update_controller.dart';
import 'ui/navigation.dart';
import 'ui/route_motion.dart';
import 'ui/screens/home/audio_import_recovery_gate.dart';
import 'ui/screens/home/home_screen.dart';
import 'ui/screens/onboarding/onboarding_screen.dart';
import 'ui/screens/settings/updates_screen.dart';
import 'ui/screens/share/widgets/transcriber_app_shell.dart';
import 'ui/screens/tablet/tablet_home_screen.dart';

import 'ui/widgets/motion_transition.dart';

class TranscriberApp extends ConsumerWidget {
  const TranscriberApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(settingsWriteErrorProvider, (_, _) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          showAppToast(ref.read(stringsProvider).errorTitle, isError: true);
        }
      });
    });
    return TranscriberAppShell(
      navigatorKey: navigatorKey,
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: const _RootGate(),
    );
  }
}

class _RootGate extends ConsumerStatefulWidget {
  const _RootGate();

  @override
  ConsumerState<_RootGate> createState() => _RootGateState();
}

class _RootGateState extends ConsumerState<_RootGate>
    with WidgetsBindingObserver {
  // The recorder can outlive a tablet layout in Android split screen.
  final _recordingPane = ProxyAnimation(kAlwaysDismissedAnimation);
  late final _tablet = TabletHomeScreen(recording: _recordingPane);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Setup exposes the switch first. Its completion is not another app launch.
    if (ref.read(settingsControllerProvider).onboarded) _scheduleUpdate();
  }

  Future<bool> _firstUpdateCheck() async {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return false;
    final strings = ref.read(stringsProvider);
    final prompt = ScaffoldMessenger.of(context).showNotice(
      SnackBar(
        content: Text(strings.updateIntro),
        duration: const Duration(seconds: 9),
        persist: false,
        action: SnackBarAction(label: strings.updateDisable, onPressed: () {}),
      ),
    );
    final reason = await prompt.closed;
    if (!mounted) return false;
    final enabled = reason != SnackBarClosedReason.action;
    if (enabled &&
        (ModalRoute.of(context)?.isCurrent != true ||
            WidgetsBinding.instance.lifecycleState !=
                AppLifecycleState.resumed ||
            ref.read(updatePreferenceProvider).asData?.value != true)) {
      return false;
    }
    final saved = await ref
        .read(updatePreferenceProvider.notifier)
        .save(enabled);
    if (!saved && mounted) {
      showAppToast(strings.updateSaveFailed, isError: true);
    }
    return saved && enabled;
  }

  void _scheduleUpdate() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final release = await ref
          .read(updateProvider.notifier)
          .onLaunch(notice: _firstUpdateCheck);
      if (!mounted ||
          release == null ||
          ModalRoute.of(context)?.isCurrent != true ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      final s = ref.read(stringsProvider);
      final theme = Theme.of(context);
      scaffoldMessengerKey.currentState?.showNotice(
        SnackBar(
          actionOverflowThreshold: 0.4,
          content: Text(
            ref.read(updateProvider).downloaded
                ? s.updateSaved(release.version)
                : s.updateNotice(release.version),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.snackBarTheme.contentTextStyle?.color,
              fontWeight: FontWeight.w500,
            ),
          ),
          duration: const Duration(seconds: 8),
          persist: false,
          action: SnackBarAction(
            label: s.updateShow,
            onPressed: () {
              if (mounted && ModalRoute.of(context)?.isCurrent == true) {
                unawaited(
                  Navigator.of(
                    context,
                  ).push<void>(fadeSlideRoute(context, const UpdatesScreen())),
                );
              }
            },
          ),
        ),
      );
    });
  }

  @override
  void dispose() {
    _recordingPane.parent = null;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    unawaited(_refreshOnResume());
  }

  Future<void> _refreshOnResume() async {
    try {
      await Future.wait<void>([
        ref.read(settingsControllerProvider.notifier).refresh(),
        ref.read(notesControllerProvider.notifier).refresh(),
      ]);
    } on Object {
      if (mounted) {
        showAppToast(ref.read(stringsProvider).errorTitle, isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final onboarded = ref.watch(
      settingsControllerProvider.select((s) => s.onboarded),
    );
    return AudioImportRecoveryGate(
      ready: onboarded,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // The setup wizard runs first on any device; afterwards wide screens use
          // the split-view, narrow ones the phone home.
          final isTablet = constraints.maxWidth >= AppTheme.tabletMinWidth;
          return MotionPane(
            value: (onboarded, onboarded && isTablet),
            child: !onboarded
                ? const OnboardingScreen()
                : isTablet
                ? _tablet
                : const HomeScreen(),
          );
        },
      ),
    );
  }
}
