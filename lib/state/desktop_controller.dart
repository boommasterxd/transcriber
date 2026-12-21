import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/l10n/app_strings.dart';
import '../data/models/desktop_preferences.dart';
import '../data/repositories/desktop_preferences_repository.dart';
import '../services/desktop/appimage_launcher.dart';
import '../services/desktop/desktop_host.dart';
import 'settings_controller.dart';

enum LoginStart { off, on, moved, external }

final setupLoginProvider = NotifierProvider<SetupLogin, bool>(SetupLogin.new);

/// Keep the draft in memory across setup pages. Merely opening or abandoning
/// setup must never create a startup entry.
final class SetupLogin extends Notifier<bool> {
  @override
  bool build() => true;

  void select(bool enabled) => state = enabled;
}

final loginStartProvider =
    AsyncNotifierProvider.autoDispose<LoginStartController, LoginStart>(
      LoginStartController.new,
    );

/// Read the operating system's actual entry each time settings are opened.
final class LoginStartController extends AsyncNotifier<LoginStart> {
  @override
  Future<LoginStart> build() => _request();

  static Future<LoginStart> _request([bool? enabled]) async {
    final result = await DesktopHost.channel.invokeMethod<String>(
      'autostart',
      enabled,
    );
    return LoginStart.values.byName(result ?? '');
  }

  /// Never replace an entry moved or managed outside of this installation.
  static Future<bool> applySetup(LoginStart? previous, bool enabled) async {
    if (previous != LoginStart.on && previous != LoginStart.off) return true;
    final target = enabled ? LoginStart.on : LoginStart.off;
    if (previous == target) return true;
    try {
      if (await _request() != previous) return false;
      return await _request(enabled) == target;
    } on Object {
      return false;
    }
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
    // Completing a registration must not depend on staying on this page.
    final link = ref.keepAlive();
    try {
      await _changeLauncher(launcher, enabled);
    } finally {
      link.close();
    }
  }

  Future<void> _changeLauncher(AppImageLauncher launcher, bool enabled) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      await launcher.setInstalled(enabled);
      return launcher.installed();
    });
    if (!ref.mounted) return;
    final registered = result.value;
    try {
      // Registration already opens the portal. Keep setup from offering a
      // second request until the desktop has answered the first one.
      if (enabled &&
          registered != null &&
          registered.enabled &&
          !registered.moved) {
        await ref.read(desktopProvider.notifier).registerLauncherShortcuts();
      }
    } finally {
      if (ref.mounted) state = result;
    }
  }
}

final class DesktopOptions {
  DesktopOptions(
    this.preferences,
    this.bindings, {
    String? problem,
    this.restoring = false,
  }) : problem = problem ?? bindings['error'];

  final DesktopPreferences preferences;
  final Map<String, String> bindings;
  final String? problem;
  final bool restoring;

  bool get portal => bindings['portal'] == 'true';

  // The portal capability bit only advertises ConfigureShortcuts (v2).
  // Version 1 can still bind, including before the first setup has finished.
  bool get usesPortal =>
      Platform.isLinux &&
      bindings['direct'] != 'true' &&
      (problem == 'portal' ||
          portal ||
          Platform.environment['XDG_SESSION_TYPE'] == 'wayland' ||
          Platform.environment.containsKey('WAYLAND_DISPLAY'));
}

final class DesktopController extends AsyncNotifier<DesktopOptions> {
  final _repository = DesktopPreferencesRepository();
  Future<void>? _pendingSave;
  bool get saving => _pendingSave != null;

  @override
  Future<DesktopOptions> build() async {
    final setup = !ref.read(settingsControllerProvider).onboarded;
    final saved = await _repository.load(setup: setup);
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
    return _restoreBindings(saved);
  }

  Future<DesktopOptions> _restoreBindings(DesktopPreferences saved) async {
    try {
      return DesktopOptions(saved, await _bind(saved, restoring: true));
    } on PlatformException catch (error) {
      return DesktopOptions(saved, const {}, problem: error.code);
    }
  }

  void _restoreAfterSetup(bool? previous, bool ready) {
    final options = state.value;
    if (ready &&
        options != null &&
        options.bindings.isEmpty &&
        options.problem != 'portal') {
      ref.invalidateSelf();
    }
  }

  Future<void> registerLauncherShortcuts() async {
    await _pendingSave;
    if (ref.mounted) await retryPortal();
  }

  /// An explicit registration must bind even when the previous session
  /// reports saved shortcuts. Only a normal startup may restore silently.
  Future<void> retryPortal() => _runExclusive(() async {
    final previous = state.asData?.value;
    if (previous == null ||
        previous.restoring ||
        !previous.preferences.hasShortcut) {
      return;
    }
    if (!previous.usesPortal) return;
    try {
      final labels = await _bind(previous.preferences, retry: true);
      if (ref.mounted) {
        state = AsyncData(DesktopOptions(previous.preferences, labels));
      }
    } on PlatformException catch (error) {
      if (ref.mounted) _report(state.value ?? previous, error.code);
    }
  });

  Future<void> configurePortal() => _runExclusive(() async {
    final previous = state.asData?.value;
    if (previous == null || !previous.portal) return;
    try {
      await DesktopHost.configureShortcuts();
    } on PlatformException {
      if (ref.mounted && identical(state.value, previous)) {
        _report(previous, 'portal');
      }
    }
  });

  Future<bool> finishSetup() async {
    await _pendingSave;
    if (!ref.mounted) return false;
    final value = await future;
    if (!ref.mounted) return false;
    if (identical(value.preferences, DesktopPreferences.fresh)) {
      await _repository.save(value.preferences);
    }
    return true;
  }

  Future<Map<String, String>> _bind(
    DesktopPreferences value, {
    bool restoring = false,
    bool retry = false,
  }) async {
    final strings = ref.read(stringsProvider);
    return await DesktopHost.channel.invokeMapMethod<String, String>('bind', {
          for (final action in DesktopShortcutAction.values)
            action.name: value.shortcut(action),
          'restore': restoring,
          if (retry) 'retry': true,
          'dictateLabel': strings.desktopShortcut,
          'showLabel': strings.desktopPillShortcut,
          'pauseLabel': strings.desktopPauseShortcut,
          'discardLabel': strings.desktopDiscardShortcut,
        }) ??
        const {};
  }

  Future<void> save(DesktopPreferences next) =>
      _runExclusive(() => _save(next));

  Future<void> _runExclusive(Future<void> Function() operation) async {
    if (saving) return;
    try {
      await (_pendingSave = operation());
    } finally {
      _pendingSave = null;
    }
  }

  Future<void> _save(DesktopPreferences next) async {
    final previous = state.asData?.value;
    if (previous == null || previous.restoring) return;
    final keys = next.shortcuts.values.where((key) => key.isNotEmpty);
    if (keys.toSet().length != keys.length) {
      _report(previous, 'duplicate');
      return;
    }
    final before = previous.preferences;
    final changed = DesktopShortcutAction.values.any(
      (action) => before.shortcut(action) != next.shortcut(action),
    );
    try {
      final labels = changed ? await _bind(next) : previous.bindings;
      try {
        await _repository.save(next);
      } on Object {
        if (changed && ref.mounted) await _bind(before, restoring: true);
        rethrow;
      }
      if (ref.mounted) {
        final current = state.value ?? previous;
        state = AsyncData(
          DesktopOptions(
            next,
            changed ? labels : current.bindings,
            problem: !changed && current.problem == 'portal' ? 'portal' : null,
          ),
        );
      }
    } on PlatformException catch (error) {
      _report(previous, error.code);
    } on Object {
      _report(previous, 'settings');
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
    state = AsyncData(DesktopOptions(previous.preferences, names));
  }
}
