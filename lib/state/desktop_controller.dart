import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/l10n/app_strings.dart';
import '../data/models/desktop_preferences.dart';
import '../data/repositories/desktop_preferences_repository.dart';
import '../services/desktop/appimage_launcher.dart';
import '../services/desktop/desktop_host.dart';
import 'settings_controller.dart';

enum LoginStart { off, on, moved, external }

final loginStartProvider =
    AsyncNotifierProvider.autoDispose<LoginStartController, LoginStart>(
      LoginStartController.new,
    );

/// Read the actual user entry each time the settings page opens. Only an
/// explicit switch or update action may pass a boolean to the native host.
final class LoginStartController extends AsyncNotifier<LoginStart> {
  @override
  Future<LoginStart> build() => _request();

  Future<LoginStart> _request([bool? enabled]) async {
    final result = await DesktopHost.channel.invokeMethod<String>(
      'autostart',
      enabled,
    );
    return LoginStart.values.byName(result ?? '');
  }

  Future<void> change(bool enabled) async {
    if (state.isLoading || state.value == LoginStart.external) return;
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() => _request(enabled));
    if (ref.mounted) state = result;
  }
}

final desktopProvider =
    AsyncNotifierProvider<DesktopController, DesktopOptions>(
      DesktopController.new,
    );

final launcherProvider =
    AsyncNotifierProvider.autoDispose<LauncherController, LauncherStatus?>(
      LauncherController.new,
    );

final class LauncherController extends AsyncNotifier<LauncherStatus?> {
  final _launcher = AppImageLauncher.current;
  bool get available => _launcher != null;

  @override
  Future<LauncherStatus?> build() async => _launcher?.installed();

  Future<void> change(bool enabled) async {
    final launcher = _launcher;
    if (launcher == null || state.isLoading) return;
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      await launcher.setInstalled(enabled);
      return launcher.installed();
    });
    if (!ref.mounted) return;
    state = result;
    if (enabled &&
        result.value?.enabled == true &&
        ref.read(desktopProvider).asData?.value.problem == 'portal') {
      ref.invalidate(desktopProvider);
    }
  }
}

final class DesktopOptions {
  const DesktopOptions(
    this.preferences,
    this.bindings, {
    this.problem,
    this.restoring = false,
  });

  final DesktopPreferences preferences;
  final Map<String, String> bindings;
  final String? problem;
  final bool restoring;

  bool get portal => bindings['portal'] == 'true';
}

final class DesktopController extends AsyncNotifier<DesktopOptions> {
  final _repository = DesktopPreferencesRepository();
  bool _saving = false;
  bool get saving => _saving;

  @override
  Future<DesktopOptions> build() async {
    final saved = await _repository.load();
    final unbound = DesktopOptions(saved, const {});
    if (!ref.mounted) return unbound;
    if (!ref.read(settingsControllerProvider).onboarded) {
      // An interrupted setup may have saved a shortcut. Defer the OS prompt
      // until completion unless the user actively assigns a key in this run.
      if (saved.hasShortcut) {
        ref.listen(
          settingsControllerProvider.select((s) => s.onboarded),
          _restoreAfterSetup,
        );
      }
      return unbound;
    }
    // Apply the saved tray and close behavior while the user is still
    // deciding whether to grant the system shortcut.
    if (saved.hasShortcut) {
      state = AsyncData(DesktopOptions(saved, const {}, restoring: true));
    }
    try {
      return DesktopOptions(saved, await _bind(saved, restoring: true));
    } on PlatformException catch (error) {
      return DesktopOptions(saved, const {}, problem: error.code);
    }
  }

  void _restoreAfterSetup(bool? previous, bool ready) {
    if (ready && state.value?.bindings.isEmpty == true) ref.invalidateSelf();
  }

  Future<Map<String, String>> _bind(
    DesktopPreferences value, {
    bool restoring = false,
  }) async {
    final strings = ref.read(stringsProvider);
    return await DesktopHost.channel.invokeMapMethod<String, String>('bind', {
          'dictate': value.dictate,
          'show': value.show,
          'restore': restoring,
          'dictateLabel': strings.desktopShortcut,
          'showLabel': strings.desktopPillShortcut,
        }) ??
        const {};
  }

  Future<void> save(DesktopPreferences next) async {
    final previous = state.asData?.value;
    if (previous == null || previous.restoring || _saving) return;
    if (next.dictate.isNotEmpty && next.dictate == next.show) {
      _report(previous, 'duplicate');
      return;
    }
    final before = previous.preferences;
    final changed = before.dictate != next.dictate || before.show != next.show;
    _saving = true;
    try {
      final labels = changed ? await _bind(next) : previous.bindings;
      try {
        await _repository.save(next);
      } on Object {
        if (changed && ref.mounted) await _bind(before, restoring: true);
        rethrow;
      }
      if (ref.mounted) state = AsyncData(DesktopOptions(next, labels));
    } on PlatformException catch (error) {
      _report(previous, error.code);
    } on Object {
      _report(previous, 'settings');
    } finally {
      _saving = false;
    }
  }

  void _report(DesktopOptions previous, String problem) {
    if (!ref.mounted) return;
    state = AsyncData(
      DesktopOptions(previous.preferences, previous.bindings, problem: problem),
    );
  }

  void shortcutsChanged(Map<String, String> names) {
    final previous = state.asData?.value;
    if (previous == null || previous.restoring) return;
    state = AsyncData(
      DesktopOptions(previous.preferences, names, problem: names['error']),
    );
  }
}
