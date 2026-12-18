import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_palette.dart';
import '../../services/desktop/desktop_host.dart';
import '../../state/desktop_controller.dart';
import '../../state/desktop_dictation.dart';
import '../../state/dictation_state.dart';
import '../keyboard/keyboard_screen.dart' show dictationStatusText;
import '../widgets/pill_face.dart';
import '../widgets/voice_level.dart';
import 'desktop_shortcut_label.dart';

/// Deliver only visible state and a bounded tail of the local draft. The
/// platform window never activates, even while the main window is hidden.
final class DesktopPill {
  AppStrings? _strings;
  bool _reduced = false;
  String _shortcut = '';
  Map<String, Object>? _lastFrame;
  Map<String, Object>? _lastConfiguration;

  static Map<String, String> trayLabels(AppStrings strings) => {
    'open': strings.desktopOpen,
    'running': strings.desktopRunning,
    'quit': strings.desktopQuit,
  };

  void configure(
    BuildContext context,
    AppStrings strings, {
    required DesktopOptions options,
    required bool recording,
    bool setup = false,
  }) {
    _strings = strings;
    _reduced = MediaQuery.disableAnimationsOf(context);
    final palette = context.palette;
    final preferences = options.preferences;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    _shortcut = _confirmationShortcut(options, strings, scale);
    final data = <String, Object>{
      'setup': setup,
      'background': !setup && preferences.background,
      'clipboard': preferences.clipboard,
      'shortcutsEnabled': !setup && preferences.hasShortcut,
      'automatic': !setup && preferences.keepVisible,
      'reducedMotion': _reduced,
      'recording': recording,
      'base': PillFace.baseColor(context).toARGB32(),
      'accent': palette.action.toARGB32(),
      'onAccent': palette.onAction.toARGB32(),
      'ink': palette.ink.toARGB32(),
      'muted': palette.muted.toARGB32(),
      'line': palette.line2.toARGB32(),
      'danger': palette.coralInk.toARGB32(),
      'scale': scale,
      'start': strings.desktopStart,
      'stop': strings.desktopStop,
      'pause': strings.recPause,
      'resume': strings.recResume,
      'discard': strings.recCancel,
      'insert': strings.desktopInsert,
      'discardText': strings.desktopDiscardText,
      'move': strings.desktopMove,
      'grantTitle': strings.desktopAllowPaste,
      'grantHelp': strings.desktopPillGrant,
      'grantAccept': strings.desktopPillAllow,
      'grantCancel': strings.cancel,
      ...trayLabels(strings),
      'title': strings.desktopPill,
    };
    if (mapEquals(data, _lastConfiguration)) return;
    _lastConfiguration = data;
    unawaited(_send('configure', data));
  }

  void present(DesktopDictation session) {
    final strings = _strings;
    if (strings == null) return;
    final notice = session.notice;
    final state = session.state;
    final waiting = session.waiting;
    final frame = <String, Object>{
      'visible': session.pinned || session.active || waiting || notice != null,
      'active': session.active,
      'waiting': waiting,
      ..._controls(session, state),
      'hint': waiting ? _insertionHint(session, strings) : '',
      'offer': notice == 'pasteOffer',
      'notice': notice != null || waiting,
      'status': _status(session, strings),
      'activity': session.active && _visualActivity(state),
      'preview': session.active ? _tail(session.preview) : '',
      'seconds': waiting ? session.remaining : state?.elapsed.inSeconds ?? 0,
      'level': _reduced
          ? 0.0
          : (voiceAmplitude(session.level) * 50).round() / 50,
    };
    if (mapEquals(frame, _lastFrame)) return;
    _lastFrame = frame;
    unawaited(_send('present', frame));
  }

  Map<String, bool> _controls(DesktopDictation session, DictationState? state) {
    final canPause = session.active && (state?.canTogglePause ?? false);
    return {
      'mainPending':
          session.inserting || state?.phase == DictationPhase.stopping,
      'live': state?.isLive ?? false,
      'paused': state?.isPaused ?? false,
      'canPause': canPause,
      'processing': session.active && !canPause,
    };
  }

  // Dots, waveform and timer communicate normal progress. Keep actual
  // warnings, paused state and connection interruptions visible.
  bool _visualActivity(DictationState? state) =>
      state?.errorCode == null &&
      const {
        DictationPhase.loading,
        DictationPhase.ready,
        DictationPhase.connecting,
        DictationPhase.recording,
        DictationPhase.correcting,
        DictationPhase.stopping,
      }.contains(state?.phase);

  String _insertionHint(DesktopDictation session, AppStrings strings) {
    if (session.inserting) return strings.desktopInserting;
    return strings.desktopConfirmInsert(_shortcut);
  }

  String _confirmationShortcut(
    DesktopOptions options,
    AppStrings strings,
    double scale,
  ) {
    final key = options.preferences.dictate;
    if (options.restoring || key.isEmpty || options.problem != null) return '';
    final label =
        options.bindings['dictate'] ?? desktopShortcutLabel(key, strings);
    final shortcut = label.trim().replaceAll(' + ', '+');
    // Keep the check mark visible between the discard button and countdown.
    final hint = strings.desktopConfirmInsert(shortcut);
    return hint.length * scale <= 29 ? shortcut : '';
  }

  Future<void> _send(String method, Map<String, Object> data) async {
    try {
      await DesktopHost.channel.invokeMethod<void>(method, data);
    } on Exception {
      _lastFrame = null;
      _lastConfiguration = null;
    }
  }

  String _status(DesktopDictation session, AppStrings strings) {
    if (session.waiting && session.notice == null) {
      return session.missed
          ? strings.desktopRetryField
          : strings.desktopChooseField;
    }
    return switch (session.notice) {
      'expired' => strings.desktopExpired,
      'uncertain' => strings.desktopNoPaste,
      'busy' => strings.desktopBusy,
      'unsupported' || 'noField' => strings.desktopNoField,
      'selectionActive' => strings.desktopSelection,
      'editorHidden' => strings.desktopFieldNotice,
      'pasteDisabled' => strings.desktopPasteDisabled,
      'pasteOffer' => '',
      'pastePrompt' => strings.desktopPastePrompt,
      'pasteDenied' => strings.desktopPasteDenied,
      'pasteReady' => strings.desktopPasteReady,
      'pasteInspect' => strings.desktopCheckClipboard,
      'pasteRich' => strings.desktopRichClipboard,
      'failed' => strings.desktopCaptureFailed,
      _ => _recordingStatus(session.state, strings),
    };
  }

  String _recordingStatus(DictationState? state, AppStrings strings) {
    return switch (state) {
      null => '',
      DictationState(errorCode: 'finalization_failed') =>
        strings.desktopNoPaste,
      DictationState(errorCode: 'editor_changed') => strings.desktopNoField,
      DictationState(errorCode: 'microphone_denied') =>
        strings.desktopCaptureFailed,
      DictationState(phase: DictationPhase.stopping) =>
        strings.desktopTranscribing,
      _ => dictationStatusText(state, strings),
    };
  }

  String _tail(String text) {
    const limit = 384;
    final tail = text.length <= limit
        ? text
        : text.substring(text.length - limit).characters.skip(1).toString();
    return tail.trim().replaceAll(RegExp(r'\s+'), ' ');
  }
}
