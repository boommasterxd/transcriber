import 'package:flutter/services.dart';

import '../../data/models/app_release.dart';
import 'github_releases.dart';

enum TransferPhase { downloading, paused, complete, failed }

class UpdateTransfer {
  const UpdateTransfer(this.release, this.phase, this.percent, {this.failure});

  final AppRelease release;
  final TransferPhase phase;
  final int percent;
  final UpdateFailure? failure;

  factory UpdateTransfer.fromMap(Map<Object?, Object?> data) {
    final release = AppRelease.fromTransfer(data);
    final phase = TransferPhase.values.byName(data['phase'] as String);
    final percent = data['percent'];
    if (percent is! int ||
        percent < 0 ||
        percent > 100 ||
        (phase == TransferPhase.complete && release.digest == null)) {
      throw const FormatException();
    }
    return UpdateTransfer(
      release,
      phase,
      percent,
      failure: switch (data['error']) {
        null => null,
        'storage' => UpdateFailure.storage,
        'invalid' => UpdateFailure.invalid,
        'blocked' => UpdateFailure.downloadBlocked,
        'rateLimit' => UpdateFailure.rateLimit,
        _ => UpdateFailure.network,
      },
    );
  }
}

class AndroidUpdates {
  static const _channel = MethodChannel('app/updates');

  Future<bool> startupAllowed() async =>
      await _channel.invokeMethod<bool>('startupAllowed') ?? false;

  Future<bool> supported() async =>
      await _channel.invokeMethod<bool>('supported') ?? false;

  Future<void> openSourceSettings() => _channel.invokeMethod<void>('source');

  Future<void> download(AppRelease release) async {
    try {
      await _channel.invokeMethod<void>('download', {
        'version': release.version,
        'bytes': release.bytes,
        'hash': release.digest,
        'published': release.published.millisecondsSinceEpoch,
        'notes': release.notes,
      });
    } on PlatformException catch (error) {
      throw error.code == 'invalid'
          ? UpdateFailure.invalid
          : UpdateFailure.downloadBlocked;
    }
  }

  Future<UpdateTransfer?> transfer({bool cancel = false}) async {
    try {
      final data = await _channel.invokeMapMethod<Object?, Object?>(
        cancel ? 'cancel' : 'transfer',
      );
      return data == null ? null : UpdateTransfer.fromMap(data);
    } on PlatformException {
      throw UpdateFailure.storage;
    }
  }

  Future<bool> prepare(
    AppRelease release,
    String hash,
    UpdateAction action,
  ) async {
    try {
      final result = await _channel.invokeMethod<String>(action.name, {
        'version': release.version,
        'hash': hash,
        'bytes': release.bytes,
      });
      return switch (result) {
        'permission' => false,
        'ready' || 'installed' => true,
        _ => throw UpdateFailure.install,
      };
    } on PlatformException catch (error) {
      throw switch (error.code) {
        'blocked' => UpdateFailure.blocked,
        'invalid' => UpdateFailure.invalid,
        'cancelled' => UpdateFailure.cancelled,
        _ => UpdateFailure.install,
      };
    }
  }
}

enum UpdateAction { verify, access, install }
