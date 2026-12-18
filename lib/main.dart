import 'app.dart';
import 'app_bootstrap.dart';
import 'core/platform.dart';
import 'core/theme/desktop_fonts.dart';
import 'keyboard_entrypoint.dart';
import 'services/desktop/appimage_launcher.dart';
import 'services/desktop/desktop_host.dart';
import 'services/desktop/window_host.dart';
import 'services/storage/desktop_reset.dart';
import 'share_entrypoint.dart';
import 'state/app_shutdown.dart';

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
  if (isDesktop) {
    await Future.wait([loadDesktopFonts(), WindowHost.readMotion()]);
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
