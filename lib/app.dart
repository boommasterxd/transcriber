import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/platform.dart';
import 'core/theme/app_theme.dart';
import 'core/toast.dart';
import 'state/notes_controller.dart';
import 'state/settings_controller.dart';
import 'state/update_controller.dart';
import 'ui/navigation.dart';
import 'ui/desktop/desktop_gate.dart';
import 'ui/desktop/desktop_routes.dart';
import 'ui/navigation_routes.dart';
import 'ui/widgets/motion_transition.dart';
import 'ui/screens/home/audio_import_recovery_gate.dart';
import 'ui/screens/home/home_screen.dart';
import 'ui/screens/onboarding/onboarding_screen.dart';
import 'ui/screens/onboarding/widgets/setup_transition.dart';
import 'ui/screens/settings/updates_screen.dart';
import 'ui/screens/share/widgets/transcriber_app_shell.dart';
import 'ui/screens/tablet/tablet_home_screen.dart';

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
      observers: [if (isDesktop) desktopRoutes],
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
  final _recordingPane = ProxyAnimation(kAlwaysDismissedAnimation);
  late final _tablet = TabletHomeScreen(recording: _recordingPane);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Completing setup is not a new launcher start.
    if (!isDesktop && ref.read(settingsControllerProvider).onboarded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_checkForUpdate());
      });
    }
  }

  bool get _inForeground =>
      mounted &&
      ModalRoute.of(context)?.isCurrent == true &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  Future<void> _checkForUpdate() async {
    final release = await ref.read(updateProvider.notifier).onLaunch();
    if (!mounted || release == null || !_inForeground) return;
    final strings = ref.read(stringsProvider);
    ScaffoldMessenger.of(context).showNotice(
      SnackBar(
        content: Text(
          ref.read(updateProvider).downloaded
              ? strings.updateSaved(release.version)
              : strings.updateNotice(release.version),
        ),
        action: SnackBarAction(
          label: strings.updateShow,
          onPressed: () {
            if (mounted && ModalRoute.of(context)?.isCurrent == true) {
              unawaited(
                openSettingsRoute(context, initialPage: const UpdatesScreen()),
              );
            }
          },
        ),
      ),
      kind: NoticeKind.update,
    );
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
        ref
            .read(notesControllerProvider.notifier)
            .recoverPendingAudioDeletions(),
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
    final home = LayoutBuilder(
      builder: (context, constraints) {
        // Keep the desktop library mounted across resizes. Replaying a page
        // entrance here would blank the whole window and dismiss search.
        if (isDesktop) {
          return SetupTransition.library(
            ready: onboarded,
            child: onboarded ? _tablet : const OnboardingScreen(),
          );
        }
        final adaptive = constraints.maxWidth >= AppTheme.tabletMinWidth;
        return MotionPane(
          value: (onboarded, onboarded && adaptive),
          child: !onboarded
              ? const OnboardingScreen()
              : adaptive
              ? _tablet
              : const HomeScreen(),
        );
      },
    );
    if (isDesktop) {
      return DesktopGate(
        ready: onboarded,
        onLaunch: _checkForUpdate,
        child: home,
      );
    }
    return AudioImportRecoveryGate(ready: onboarded, child: home);
  }
}
