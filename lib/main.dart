import 'dart:io' show Platform, exit;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'app_bootstrap.dart';
import 'core/platform.dart';
import 'keyboard_entrypoint.dart';
import 'services/desktop/appimage_launcher.dart';
import 'services/desktop/desktop_host.dart';
import 'services/desktop/window_host.dart';
import 'services/desktop/windows_setup.dart';
import 'services/storage/desktop_reset.dart';
import 'share_entrypoint.dart';
import 'state/app_shutdown.dart';
import 'ui/desktop/installer/installer_app.dart';

/// Shares the packaged engine and UI without opening the user's profile.
@pragma('vm:entry-point')
Future<void> installerMain(List<String> arguments) async {
  // The VM retains named entry points. Keep the installer graph Windows-only.
  if (!Platform.isWindows) return;
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final setup = await WindowsSetup.load(arguments);
    await WindowHost.readMotion();
    runApp(withDesktopMotion(InstallerApp(setup: setup)));
  } on Exception {
    // Let the parent report a launch failure, distinct from user cancellation.
    exit(1);
  }
}

/// Entry point for the translucent ShareActivity (the see-through share
/// overlay). Defined here in the main library, not in share_entrypoint.dart,
/// because Flutter resolves a named Dart entrypoint against the root library in
/// AOT/release builds; a named entrypoint in another file is unreliable there.
@pragma('vm:entry-point')
Future<void> shareMain() => runShareEntrypoint();

/// Entry point used by the Android InputMethodService's dedicated engine.
@pragma('vm:entry-point')
Future<void> keyboardMain() => runKeyboardEntrypoint();

@pragma('vm:entry-point')
Future<void> pillMain() => runKeyboardEntrypoint(pill: true);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final family in ['Geist', 'Lucide']) {
      final path = 'assets/fonts/${family.toLowerCase()}/LICENSE.txt';
      yield LicenseEntryWithLineBreaks([
        family,
      ], await rootBundle.loadString(path));
    }
  });
  if (isDesktop) {
    await WindowHost.readMotion();
    // The launcher must work even when the keyring is locked. Its settings
    // provide a retry if the menu cannot be updated at startup.
    AppImageLauncher.current?.reconcile().ignore();
  }
  await bootstrapApplication();
}

Future<void> bootstrapApplication({
  Future<AppBootstrapData> Function()? loadBootstrap,
}) => runBootstrappedApp(
  app: const TranscriberApp(),
  loadBootstrap: loadBootstrap,
  shutdown: isDesktop
      ? BootstrapShutdown(
          drain: drainAppWork,
          finish: DesktopHost.quit,
          reset: loadBootstrap == null ? const DesktopReset() : null,
        )
      : null,
);
