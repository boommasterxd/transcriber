import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/recording_gesture.dart';
import '../data/models/remote_provider.dart';
import '../data/repositories/settings_repository.dart';
import '../services/desktop/desktop_dictation_platform.dart';
import '../services/desktop/desktop_insertion.dart';
import '../services/dictation/live_transcription.dart';
import '../services/dictation/live_transcription_client_factory.dart';
import 'dictation_controller.dart';
import 'dictation_state.dart';
import 'pending_dictation.dart';

final desktopClientFactoryProvider = Provider<LiveTranscriptionClientFactory>(
  (_) => createLiveTranscriptionClient,
);

/// Tap to toggle, hold to dictate. A second press finishes a latched take
/// immediately, so its release must never stop the next take.
final class DesktopDictation extends ChangeNotifier {
  DesktopDictation(this._repository, {required this.clientFactory});

  final SettingsRepository _repository;
  final LiveTranscriptionClientFactory clientFactory;
  DictationController? _controller;
  DesktopDictationPlatform? _platform;
  PendingDictation? _pending;
  Timer? _noticeTimer;
  Timer? _previewTimer;
  bool _reducedMotion = false;

  set reducedMotion(bool reduced) {
    if (_reducedMotion == reduced) return;
    _reducedMotion = reduced;
    _syncMeter();
  }

  void _syncMeter() {
    if (_reducedMotion || _controller?.state.isLive != true) {
      _previewTimer?.cancel();
      _previewTimer = null;
      return;
    }
    _previewTimer ??= Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!_disposed && active) notifyListeners();
    });
  }

  bool _started = false;
  bool _held = false;
  bool _closing = false;
  bool _disposed = false;
  bool _pinned = false;
  String? _notice;
  DictationState? _error;

  bool get pinned => _pinned;
  bool get active => _controller != null;
  bool get waiting => _pending != null;
  bool get draftPending => _pending?.draft ?? false;
  bool get inserting => _pending?.inserting ?? false;
  bool get missed => _pending?.missed ?? false;
  int get remaining => _pending?.remaining ?? 0;
  String? get notice => _notice;
  DictationState? get state => _controller?.state ?? _error;
  String get preview => _platform?.preview ?? '';
  double get level => _controller?.waveformLevel.value ?? 0;

  bool get dismissible =>
      !active &&
      !waiting &&
      _notice != null &&
      _notice != 'pasteOffer' &&
      _notice != 'pastePrompt';

  void dismissNotice() {
    if (dismissible) pin(false);
  }

  void pin(bool value) {
    if (!value && dismissible) {
      _pinned = false;
      _message(null);
      return;
    }
    if (_pinned == value) return;
    _pinned = value;
    notifyListeners();
  }

  void press(
    String id, {
    required bool clipboard,
    required RemoteProviderId captureProvider,
    bool click = false,
  }) {
    if (_disposed) return;
    if (active) {
      finish();
      return;
    }
    if (_closing || waiting) {
      unawaited(DesktopInsertion.release(id));
      return;
    }
    if (id.isEmpty && click) {
      _message('unsupported');
      return;
    }
    _held = !click;
    _noticeTimer?.cancel();
    _notice = null;
    _error = null;
    final platform = DesktopDictationPlatform(
      id.isEmpty ? DesktopDictationPlatform.withoutField : id,
      clipboard: clipboard,
      onPreview: notifyListeners,
    );
    final controller = DictationController(
      settingsRepository: _repository,
      platform: platform,
      clientFactory: clientFactory,
    );
    _controller = controller;
    _platform = platform;
    controller.addListener(_changed);
    unawaited(_start(controller, platform, captureProvider));
    notifyListeners();
  }

  Future<void> _start(
    DictationController controller,
    DesktopDictationPlatform platform,
    RemoteProviderId captureProvider,
  ) async {
    try {
      final valid = await platform.activate();
      if (_controller != controller) return;
      if (!valid) {
        await _end('noField');
        return;
      }
      await controller.attachEditor();
      if (_controller != controller) return;
      _started = true;
      await controller.start(captureProvider: captureProvider);
    } on Object {
      if (_controller == controller) await _end('failed');
    }
  }

  void release(int millis) {
    final finish = _held && millis >= recordingHoldDelay.inMilliseconds;
    _held = false;
    if (finish) unawaited(_finish());
  }

  void busy(String id) {
    if (id.isNotEmpty) unawaited(DesktopInsertion.release(id));
    noticeWhenIdle('busy');
  }

  void noticeWhenIdle(String notice) {
    if (!_disposed && !active && !waiting) _message(notice);
  }

  void dismissOffer() {
    if (_notice == 'pasteOffer') _message(null);
  }

  void targetNotice(String notice) {
    if (!active) _message(notice);
  }

  void finish() {
    _held = false;
    unawaited(_finish());
  }

  Future<void> _finish() async {
    final controller = _controller;
    if (controller == null) return;
    if (!_started) {
      await _end(null);
      return;
    }
    if (controller.state.phase != DictationPhase.stopping) {
      _platform?.prepareInsertion(automatic: false);
      await controller.stop();
    }
  }

  void _changed() {
    final controller = _controller;
    if (controller == null || _disposed) return;
    final phase = controller.state.phase;
    if (phase == DictationPhase.error) {
      _error = controller.state;
      unawaited(_end('error'));
    } else if (_started && !controller.state.isActive) {
      final result = _platform?.takePendingText();
      if (result != null) {
        _pending = PendingDictation(
          result.text,
          notifyListeners,
          _expire,
          draft: result.draft,
        );
      }
      final notice = result == null ? null : _platform?.insertionNotice;
      unawaited(_end(notice == 'pasteRequired' ? 'pasteOffer' : notice));
    } else {
      if (phase == DictationPhase.stopping) {
        _platform?.prepareInsertion(automatic: true);
      }
      _syncMeter();
      notifyListeners();
    }
  }

  Future<void> confirm({required bool clipboard}) async {
    final pending = _pending;
    if (pending == null || pending.inserting) return;
    if (_notice != null) _message(null);
    final result = await pending.confirm(clipboard: clipboard);
    if (result == null || _pending != pending) return;
    if (result == InsertionResult.notSent) {
      _message(
        pending.notice == 'pasteRequired' ? 'pasteOffer' : pending.notice,
      );
      return;
    }
    _pending = null;
    _message(result == InsertionResult.uncertain ? 'uncertain' : null);
  }

  void _expire() {
    _pending?.dispose();
    _pending = null;
    _message('expired');
  }

  Future<void> cancel() {
    _pending?.dispose();
    _pending = null;
    return _end(null);
  }

  Future<void> shortcut(String action) async {
    if (action == 'shortcutPause' && state?.canTogglePause == true) {
      pause();
    } else if (action == 'shortcutDiscard' &&
        (active || waiting) &&
        !inserting) {
      await cancel();
    }
  }

  void pause() {
    final controller = _controller;
    if (controller == null) return;
    _held = false;
    unawaited(controller.togglePause());
  }

  void _message(String? value) {
    if (_disposed) return;
    _noticeTimer?.cancel();
    _notice = value;
    if (value != 'error') _error = null;
    final clipboardBlocked = DesktopInsertion.clipboardRefusals.contains(value);
    if (value != null && !(waiting && clipboardBlocked)) {
      _noticeTimer = Timer(switch (value) {
        'pasteOffer' => const Duration(seconds: 45),
        'pastePrompt' => const Duration(seconds: 130),
        _ => const Duration(seconds: 10),
      }, () => _message(null));
    }
    notifyListeners();
  }

  Future<void> _end(String? message) async {
    final controller = _controller;
    final platform = _platform;
    if (controller == null || platform == null) {
      _message(message);
      return;
    }
    platform.revoke();
    controller.removeListener(_changed);
    _controller = null;
    _platform = null;
    _closing = true;
    _started = false;
    _held = false;
    _previewTimer?.cancel();
    _previewTimer = null;
    _message(message);
    try {
      await controller.cancel();
    } on Object {
      // A revoked take cannot be retried or delivered to a later editor.
    } finally {
      controller.dispose();
      try {
        await platform.close();
      } on Object {
        if (message == null) noticeWhenIdle('failed');
      } finally {
        _closing = false;
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _noticeTimer?.cancel();
    _previewTimer?.cancel();
    unawaited(cancel());
    super.dispose();
  }
}
