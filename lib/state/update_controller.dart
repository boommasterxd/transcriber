import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/platform.dart';
import '../data/models/app_release.dart';
import '../data/repositories/update_preferences.dart';
import '../services/updates/android_updates.dart';
import '../services/updates/github_releases.dart';
import '../services/updates/desktop_updates.dart';
import 'app_version_provider.dart';
import 'settings_controller.dart';

part 'update_view.dart';

final updateProvider = NotifierProvider<UpdateController, UpdateView>(
  UpdateController.new,
);

final updatePreferenceProvider = AsyncNotifierProvider<UpdatePreference, bool>(
  UpdatePreference.new,
);
final updateSupportProvider = FutureProvider<bool>(
  (ref) async => isDesktop || await AndroidUpdates().supported(),
);

class UpdatePreference extends AsyncNotifier<bool> {
  final _preferences = UpdatePreferences();

  @override
  Future<bool> build() => _preferences.automatic(
    fallback: !isDesktop || !ref.read(settingsControllerProvider).onboarded,
  );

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
/// new download or exports a file without a user action.
class UpdateController extends Notifier<UpdateView> {
  UpdateController({
    AndroidUpdates? platform,
    GitHubReleases Function()? client,
    DateTime Function()? now,
  }) : _platform = platform ?? AndroidUpdates(),
       _now = now ?? DateTime.now,
       _client = client ?? GitHubReleases.new;

  final AndroidUpdates _platform;
  final DateTime Function() _now;
  DateTime? _lastSuccess;
  final GitHubReleases Function() _client;
  GitHubReleases? _active;
  String? _verified;
  final _desktop = DesktopUpdates();
  bool _reading = false;
  bool _cancelling = false;
  bool _entered = false;

  @override
  UpdateView build() {
    ref.onDispose(() {
      _active?.close();
      _desktop.cancel();
    });
    return const UpdateView();
  }

  Future<AppRelease?> onLaunch() async {
    if (_entered) return null;
    _entered = true;
    try {
      if (!isDesktop && (!await _platform.startupAllowed() || !ref.mounted)) {
        return null;
      }
      if (!await _automatic() ||
          !ref.mounted ||
          state.stage != UpdateStage.idle) {
        return null;
      }
      await check();
      if (!ref.mounted || !_canNotify) return null;
      final release = state.latest;
      if (!await ref.read(updateSupportProvider.future) || !ref.mounted) {
        return null;
      }
      if (!_canNotify || !identical(release, state.latest)) return null;
      return state.latest;
    } on Object {
      return null;
    }
  }

  bool get _canNotify =>
      state.available &&
      (state.stage == UpdateStage.listed || state.downloaded) &&
      state.failure == null &&
      state.latest.bytes > 0 &&
      ref.read(updatePreferenceProvider).asData?.value == true;

  Future<bool> _automatic() async {
    try {
      if (!await ref.read(updatePreferenceProvider.future) || !ref.mounted) {
        return false;
      }
      return ref.mounted &&
          ref.read(updatePreferenceProvider).asData?.value == true;
    } on Object {
      // An unreadable preference must not trigger a network request.
      return false;
    }
  }

  bool get _fresh {
    final last = _lastSuccess;
    if (last == null) return false;
    final age = _now().difference(last);
    return !age.isNegative && age < const Duration(minutes: 5);
  }

  /// Only entering Updates can refresh the listing. Resuming the activity
  /// must only resync any running transfer.
  Future<void> onOpen() async {
    if (state.busy ||
        state.downloaded ||
        state.stage == UpdateStage.paused ||
        _fresh) {
      return refreshTransfer();
    }
    final before = state;
    final enabled = await _automatic();
    if (!ref.mounted || !identical(before, state)) return;
    if (enabled && ref.read(updatePreferenceProvider).asData?.value == true) {
      await check();
    } else {
      await refreshTransfer();
    }
  }

  Future<void> check() async {
    if (state.busy) return;
    state = UpdateView._checking(state);
    _verified = null;
    final client = _active = _client();
    try {
      final installed = await ref.read(appVersionProvider.future);
      if (!ref.mounted) return;
      final releases = await client.list();
      if (!ref.mounted) return;
      final listing = UpdateView(
        stage: UpdateStage.listed,
        releases: releases,
        available: releases.first.newerThan(installed),
      );
      _lastSuccess = _now();
      await _restore(listing);
    } on Object catch (error) {
      if (ref.mounted) {
        await _restore(
          UpdateView(failure: _failure(error), history: state.history),
        );
      }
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
      if (isDesktop) {
        await _downloadDesktop(before);
        return;
      }
      await _platform.download(before.latest);
      if (ref.mounted) await refreshTransfer();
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

  Future<void> _downloadDesktop(UpdateView before) async {
    try {
      await _desktop.download(before.latest, (percent) {
        if (ref.mounted) {
          state = before.move(UpdateStage.downloading, progress: percent);
        }
      });
      if (ref.mounted) state = before.move(UpdateStage.ready);
    } on UpdateFailure catch (reason) {
      if (reason != UpdateFailure.cancelled) rethrow;
      if (ref.mounted) state = before;
    }
  }

  Future<void> installOnDesktop(Future<void> Function() after) async {
    if (!isDesktop || state.stage != UpdateStage.ready || !_desktop.ready) {
      return;
    }
    final before = state;
    state = before.move(UpdateStage.installing);
    try {
      await _desktop.install(before.latest);
      await after();
    } on Object catch (error) {
      if (!ref.mounted) return;
      final invalid = error == UpdateFailure.invalid;
      state = before.move(
        invalid || !_desktop.ready ? UpdateStage.listed : UpdateStage.ready,
        error: invalid ? UpdateFailure.invalid : UpdateFailure.install,
      );
    }
  }

  Future<void> cancel() async {
    if (isDesktop) {
      _desktop.cancel();
      return;
    }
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
    if (isDesktop) {
      state = listing;
      return;
    }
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
        await _verify();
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

  Future<void> refreshTransfer() async {
    if (isDesktop) return;
    if (_reading || _cancelling) return;
    _reading = true;
    try {
      if (state.stage == UpdateStage.idle ||
          state.stage == UpdateStage.paused ||
          state.stage == UpdateStage.downloading) {
        await _restore(state);
      }
    } finally {
      _reading = false;
    }
  }

  Future<void> _verify() async {
    final before = state;
    try {
      final destination = await _platform.prepare(
        before.latest,
        _verified!,
        UpdateAction.verify,
      );
      if (!ref.mounted || !identical(before, state)) return;
      state = before.move(switch (destination) {
        'downloads' => UpdateStage.ready,
        'picker' => UpdateStage.chooseLocation,
        _ => throw UpdateFailure.invalid,
      });
    } on Object catch (error) {
      if (ref.mounted && identical(before, state)) {
        state = before.move(UpdateStage.listed, error: _failure(error));
      }
    }
  }

  Future<void> saveApk() async {
    final before = state;
    final hash = _verified;
    if (isDesktop || hash == null || !before.downloaded) return;
    final picker =
        before.stage == UpdateStage.chooseLocation ||
        before.stage == UpdateStage.exported;
    state = before.move(UpdateStage.saving);
    try {
      final name = await _platform.prepare(
        before.latest,
        hash,
        UpdateAction.save,
      );
      if (!ref.mounted) return;
      state = name == null
          ? before
          : before.move(
              picker ? UpdateStage.exported : UpdateStage.saved,
              name: name,
            );
    } on Object catch (error) {
      if (!ref.mounted) return;
      final invalid = error == UpdateFailure.invalid;
      state = before.move(
        invalid ? UpdateStage.listed : before.stage,
        name: before.filename,
        error: invalid ? UpdateFailure.invalid : UpdateFailure.storage,
      );
    }
  }

  Future<void> openDownloads() async {
    final before = state;
    if (before.stage != UpdateStage.saved) return;
    try {
      await _platform.openDownloads();
    } on Object {
      if (ref.mounted && identical(state, before)) {
        state = before.move(
          before.stage,
          name: before.filename,
          error: UpdateFailure.downloads,
        );
      }
    }
  }

  UpdateFailure _failure(Object error) => switch (error) {
    UpdateFailure reason => reason,
    FormatException() => UpdateFailure.invalid,
    _ => UpdateFailure.network,
  };
}
