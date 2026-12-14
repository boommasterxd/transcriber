part of 'update_controller.dart';

enum UpdateStage {
  idle,
  checking,
  listed,
  downloading,
  paused,
  verifying,
  permission,
  ready,
  installing,
}

class UpdateView {
  const UpdateView({
    this.stage = UpdateStage.idle,
    this.releases = const [],
    this.available = false,
    this.percent = 0,
    this.failure,
    this.transferring,
  }) : previous = null;

  UpdateView._checking(UpdateView current)
    : stage = UpdateStage.checking,
      previous = current.releases.isEmpty && current.failure == null
          ? null
          : current,
      releases = const [],
      available = false,
      percent = 0,
      failure = null,
      transferring = null;

  final UpdateStage stage;
  final List<AppRelease> releases;
  final bool available;
  final int percent;
  final UpdateFailure? failure;
  final AppRelease? transferring;

  /// Presentation only. Operations must use the live stage and release data.
  final UpdateView? previous;
  bool get refreshing => previous != null;
  UpdateView get displayed => previous ?? this;

  AppRelease get latest => releases.first;

  bool get downloaded =>
      stage == UpdateStage.ready || stage == UpdateStage.permission;

  bool get busy => switch (stage) {
    UpdateStage.checking ||
    UpdateStage.downloading ||
    UpdateStage.verifying ||
    UpdateStage.installing => true,
    _ => false,
  };

  UpdateView move(UpdateStage next, {int progress = 0, UpdateFailure? error}) =>
      UpdateView(
        stage: next,
        releases: releases,
        available: available,
        percent: progress,
        failure: error,
      );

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
      transferring: active ? release : null,
      percent: transfer.percent,
      failure: transfer.failure,
    );
  }

  UpdateView get _withoutTransfer =>
      stage == UpdateStage.downloading || stage == UpdateStage.paused
      ? move(UpdateStage.listed)
      : this;
}
