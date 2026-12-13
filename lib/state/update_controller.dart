import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/app_release.dart';
import '../data/repositories/update_preferences.dart';
import '../services/updates/android_updates.dart';
import '../services/updates/github_releases.dart';
import 'app_version_provider.dart';

part 'update_view.dart';

final updateProvider = NotifierProvider<UpdateController, UpdateView>(
  UpdateController.new,
);

final updatePreferenceProvider = AsyncNotifierProvider<UpdatePreference, bool>(
  UpdatePreference.new,
);
final updateSupportProvider = FutureProvider<bool>(
  (ref) => AndroidUpdates().supported(),
);

class UpdatePreference extends AsyncNotifier<bool> {
  final _preferences = UpdatePreferences();

  @override
  Future<bool> build() => _preferences.automatic();

  Future<bool> save(bool enabled) async {
    final previous = state;
    if (previous.isLoading) return false;
    state = const AsyncLoading();
    try {
      await _preferences.setAutomatic(enabled);
      if (ref.mounted) state = AsyncData(enabled);
      return true;
    } on Object {
      if (ref.mounted) state = previous;
      return false;
    }
  }
}

/// One operation for the main engine. Returning from Android never triggers a
/// new download or commits an installation without a user action.
class UpdateController extends Notifier<UpdateView> {
  UpdateController({
    AndroidUpdates? platform,
    GitHubReleases Function()? client,
  }) : _platform = platform ?? AndroidUpdates(),
       _client = client ?? GitHubReleases.new;

  final AndroidUpdates _platform;
  final GitHubReleases Function() _client;
  GitHubReleases? _active;
  String? _verified;
  bool _reading = false;
  bool _cancelling = false;
  bool _entered = false;

  @override
  UpdateView build() {
    ref.onDispose(() => _active?.close());
    return const UpdateView();
  }

  Future<AppRelease?> onLaunch({Future<bool> Function()? notice}) async {
    if (_entered) return null;
    _entered = true;
    try {
      if (!await _canCheck(notice) || !ref.mounted) return null;
      await check();
      if (!ref.mounted ||
          !state.available ||
          (state.stage != UpdateStage.listed && !state.downloaded) ||
          ref.read(updatePreferenceProvider).asData?.value != true) {
        return null;
      }
      if (!await ref.read(updateSupportProvider.future) || !ref.mounted) {
        return null;
      }
      return state.latest;
    } on Object {
      return null;
    }
  }

  Future<bool> _canCheck(Future<bool> Function()? notice) async {
    if (!await _platform.startupAllowed() || !ref.mounted) return false;
    if (!await ref.read(updatePreferenceProvider.future) || !ref.mounted) {
      return false;
    }
    if (notice != null && await UpdatePreferences().firstCheck()) {
      if (!ref.mounted || !await notice() || !ref.mounted) return false;
    }
    if (state.stage != UpdateStage.idle ||
        ref.read(updatePreferenceProvider).asData?.value != true) {
      return false;
    }
    return true;
  }

  Future<void> check() async {
    if (state.busy) return;
    state = const UpdateView(stage: UpdateStage.checking);
    _verified = null;
    final client = _active = _client();
    try {
      final installed = await ref.read(appVersionProvider.future);
      if (!ref.mounted) return;
      final releases = await client.list();
      if (!ref.mounted) return;
      await _restore(
        UpdateView(
          stage: UpdateStage.listed,
          releases: releases,
          available: releases.first.newerThan(installed),
        ),
      );
    } on Object catch (error) {
      if (ref.mounted) await _restore(UpdateView(failure: _failure(error)));
    } finally {
      client.close();
      _active = null;
    }
  }

  Future<void> download() async {
    if (!state.available ||
        state.latest.bytes == 0 ||
        (state.stage != UpdateStage.listed &&
            state.stage != UpdateStage.paused)) {
      return;
    }
    final before = state;
    state = state.move(UpdateStage.downloading, progress: before.percent);
    try {
      await _platform.download(before.latest);
      if (ref.mounted) await refreshAccess();
    } on Object catch (error) {
      if (ref.mounted) {
        state = before.move(
          before.stage,
          progress: before.percent,
          error: _failure(error),
        );
      }
    }
  }

  Future<void> cancel() async {
    if (state.stage != UpdateStage.downloading &&
        state.stage != UpdateStage.paused) {
      return;
    }
    if (_cancelling) return;
    _cancelling = true;
    try {
      await _restore(state, cancel: true);
    } finally {
      _cancelling = false;
    }
  }

  Future<void> _restore(UpdateView listing, {bool cancel = false}) async {
    final before = state;
    try {
      final transfer = await _platform.transfer(cancel: cancel);
      final installed = await ref.read(appVersionProvider.future);
      if (!ref.mounted ||
          !identical(before, state) ||
          (_cancelling && !cancel)) {
        return;
      }
      state = listing._withTransfer(transfer, installed);
      if (state.stage == UpdateStage.verifying) {
        _verified = transfer?.release.digest;
        await _prepare(UpdateAction.verify);
      }
    } on Object catch (error) {
      if (!ref.mounted || !identical(before, state)) return;
      final fallback = listing._withoutTransfer;
      state = fallback.move(
        fallback.stage,
        error: listing.failure ?? _failure(error),
      );
    }
  }

  Future<void> openSourceSettings() async {
    if (state.stage != UpdateStage.permission) return;
    try {
      await _platform.openSourceSettings();
    } on Object {
      if (ref.mounted) {
        state = state.move(
          UpdateStage.permission,
          error: UpdateFailure.blocked,
        );
      }
    }
  }

  Future<void> refreshAccess() async {
    if (_reading || _cancelling) return;
    _reading = true;
    try {
      if (state.downloaded) {
        await _prepare(UpdateAction.access);
      } else if (state.stage == UpdateStage.idle ||
          state.stage == UpdateStage.paused ||
          state.stage == UpdateStage.downloading) {
        await _restore(state);
      }
    } finally {
      _reading = false;
    }
  }

  Future<void> install() async {
    if (state.stage == UpdateStage.ready) await _prepare(UpdateAction.install);
  }

  Future<void> _prepare(UpdateAction action) async {
    final hash = _verified;
    if (hash == null) return;
    final install = action == UpdateAction.install;
    state = state.move(
      install ? UpdateStage.installing : UpdateStage.verifying,
    );
    try {
      final granted = await _platform.prepare(state.latest, hash, action);
      if (ref.mounted) {
        state = state.move(
          granted ? UpdateStage.ready : UpdateStage.permission,
        );
      }
    } on Object catch (error) {
      if (!ref.mounted) return;
      final reason = error is UpdateFailure ? error : UpdateFailure.install;
      final stage = switch (reason) {
        UpdateFailure.invalid => UpdateStage.listed,
        UpdateFailure.blocked => UpdateStage.permission,
        _ => install ? UpdateStage.ready : UpdateStage.listed,
      };
      state = state.move(stage, error: reason);
    }
  }

  UpdateFailure _failure(Object error) => switch (error) {
    UpdateFailure reason => reason,
    FormatException() => UpdateFailure.invalid,
    _ => UpdateFailure.network,
  };
}
