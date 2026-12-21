part of 'update_controller.dart';

enum UpdateStage {
  idle,
  checking,
  listed,
  downloading,
  paused,
  verifying,
  chooseLocation,
  saving,
  saved,
  exported,
  ready,
  installing,
}

class UpdateView {
  const UpdateView({
    this.stage = UpdateStage.idle,
    this.releases = const [],
    List<AppRelease>? history,
    this.available = false,
    this.progress = (percent: 0, release: null),
    this.failure,
  }) : filename = null,
       history = history ?? releases,
       previous = null;

  UpdateView._checking(UpdateView current)
    : filename = null,
      stage = UpdateStage.checking,
      previous = current.releases.isEmpty && current.failure == null
          ? null
          : current,
      releases = const [],
      history = current.history,
      available = false,
      progress = (percent: 0, release: null),
      failure = null;

  final UpdateStage stage;
  final List<AppRelease> releases;

  /// Read-only release notes can survive an offline check across page visits.
  /// Never use these entries to select an APK.
  final List<AppRelease> history;
  final bool available;
  final ({int percent, AppRelease? release}) progress;
  int get percent => progress.percent;
  AppRelease? get transferring => progress.release;
  final UpdateFailure? failure;
  final String? filename;

  /// Presentation only. Operations must use the live stage and release data.
  final UpdateView? previous;
  bool get refreshing => stage == UpdateStage.checking && previous != null;
  UpdateView get displayed => refreshing ? previous! : this;

  AppRelease get latest => releases.first;

  bool get downloaded =>
      stage == UpdateStage.ready ||
      stage == UpdateStage.chooseLocation ||
      stage == UpdateStage.saved ||
      stage == UpdateStage.exported;

  bool get busy => switch (stage) {
    UpdateStage.checking ||
    UpdateStage.downloading ||
    UpdateStage.saving ||
    UpdateStage.verifying ||
    UpdateStage.installing => true,
    _ => false,
  };

  UpdateView._move(
    UpdateView current,
    this.stage,
    int percent,
    this.failure,
    this.filename,
  ) : releases = current.releases,
      history = current.history,
      available = current.available,
      progress = (percent: percent, release: null),
      previous = stage == UpdateStage.saving ? current : null;

  UpdateView move(
    UpdateStage next, {
    int progress = 0,
    UpdateFailure? error,
    String? name,
  }) => UpdateView._move(this, next, progress, error, name);

  /// An in-flight older release can still be cancelled. A newer GitHub
  /// listing takes precedence before presenting any file for installation.
  UpdateView _withTransfer(UpdateTransfer? transfer, String installed) {
    if (transfer == null || !transfer.release.newerThan(installed)) {
      return _withoutTransfer;
    }
    final release = transfer.release;
    final active = transfer.phase == TransferPhase.downloading;
    if (!active && releases.isNotEmpty && !latest.matches(release)) {
      return _withoutTransfer;
    }
    if (active &&
        stage == UpdateStage.downloading &&
        percent == transfer.percent &&
        transferring?.matches(release) == true) {
      return this;
    }
    return UpdateView(
      stage: switch (transfer.phase) {
        TransferPhase.downloading => UpdateStage.downloading,
        TransferPhase.paused => UpdateStage.paused,
        TransferPhase.complete => UpdateStage.verifying,
        TransferPhase.failed => UpdateStage.listed,
      },
      available: releases.isEmpty || available,
      releases: releases.isEmpty ? [release] : releases,
      history: history.isEmpty ? null : history,
      progress: (percent: transfer.percent, release: active ? release : null),
      failure: transfer.failure,
    );
  }

  UpdateView get _withoutTransfer =>
      stage == UpdateStage.downloading || stage == UpdateStage.paused
      ? move(UpdateStage.listed)
      : this;
}
