import 'dart:async';

import 'package:flutter/services.dart';
import 'package:record/record.dart';

import '../../core/app_dictation_focus.dart';
import '../audio/desktop_microphone.dart';
import '../audio/pcm_level.dart';
import '../dictation/dictation_platform.dart';
import '../dictation/live_transcription.dart';
import '../dictation/pill_preview.dart';
import 'desktop_host.dart';
import 'desktop_insertion.dart';

/// The recording outlives its initial field. Composition stays in the pill.
final class DesktopDictationPlatform
    with DictationDisplay
    implements PreviewOnlyPlatform {
  @override
  MethodChannel get methods => DesktopHost.channel;

  static const withoutField = DesktopInsertion.withoutField;

  DesktopDictationPlatform(this.id, {required this.clipboard, this.onPreview});

  final void Function()? onPreview;

  final String id;
  final bool clipboard;
  final _events = StreamController<DictationPlatformEvent>.broadcast(
    sync: true,
  );
  AudioRecorder? _recorder;
  DesktopMicrophone? _microphone;
  StreamSubscription<Uint8List>? _audio;
  bool _revoked = false;
  bool _activated = false;
  bool _committed = false;
  DesktopInsertion? _insertion;
  AppInsertion? _initialField;
  ({String text, bool draft})? _pending;
  String _preview = '';
  String get preview => _preview;

  @override
  Stream<DictationPlatformEvent> get events => _events.stream;

  bool _owns(String sessionId) => id.isNotEmpty && !_revoked && sessionId == id;

  @override
  Future<KeyboardEditorState> editorState() async => KeyboardEditorState(
    sessionId: id,
    visible: !_revoked,
    supported: !_revoked,
    microphoneGranted: true,
  );

  void revoke() {
    if (_revoked) return;
    _revoked = true;
    _initialField?.close();
    _preview = '';
    _pending = null;
    unawaited(_insertion?.close() ?? DesktopInsertion.release(id));
  }

  // Validate at activation, before reading settings and negotiating a model.
  // A screenshot during the handshake must not cancel an accepted take.
  Future<bool> activate() async {
    if (!_owns(id)) return false;
    if (id == AppDictationFocus.id) {
      _initialField = AppInsertion.capture();
      if (_initialField == null) return false;
    }
    final validation = id == withoutField
        ? Future.value(true)
        : DesktopHost.channel.invokeMethod<bool>('validate', id);
    _microphone ??= DesktopMicrophone(() => _recorder ??= AudioRecorder());
    _activated = await validation == true && _owns(id);
    return _activated;
  }

  void prepareInsertion({required bool automatic}) {
    // A time limit is not a user gesture and cannot select a new field.
    if (_revoked || (automatic && id == withoutField)) return;
    _insertion ??= DesktopInsertion.atStop(
      id,
      automatic: automatic,
      initialField: _initialField,
    );
  }

  String? get insertionNotice => _insertion?.notice;

  ({String text, bool draft})? takePendingText() {
    final text = _pending;
    _pending = null;
    return text;
  }

  @override
  Future<void> startRecording(String sessionId, int sampleRate) async {
    final microphone = _microphone;
    if (!_activated || !_owns(sessionId) || microphone == null) {
      throw PlatformException(code: 'editor_changed');
    }
    try {
      final stream = await microphone.start(sampleRate);
      if (_revoked) {
        await microphone.stop();
        return;
      }
      _audio = stream.listen(
        _onAudio,
        onDone: _captureFailed,
        onError: (Object _) => _captureFailed(),
      );
    } on Object {
      throw PlatformException(code: 'microphone_denied');
    }
  }

  void _onAudio(Uint8List bytes) {
    if (_revoked || _audio == null) return;
    _events.add(
      DictationAudioChunk(sessionId: id, pcm: bytes, level: pcmLevel(bytes)),
    );
  }

  void _captureFailed() {
    if (_revoked || _audio == null) return;
    _events.add(DictationPlatformFailure(id, 'microphone_denied'));
  }

  @override
  Future<void> pauseRecording(String sessionId) async {
    if (_owns(sessionId)) await _microphone?.pause();
  }

  @override
  Future<void> resumeRecording(String sessionId) async {
    if (_owns(sessionId)) await _microphone?.resume();
  }

  @override
  Future<bool> stopRecording(String sessionId) async {
    if (sessionId != id) return false;
    final audio = _audio;
    _audio = null;
    try {
      await audio?.cancel();
    } finally {
      await _microphone?.stop();
    }
    return !_revoked;
  }

  @override
  Future<bool> setComposingText(
    String sessionId,
    String text, {
    int draftLength = 0,
  }) async {
    if (!_owns(sessionId)) return false;
    final next = pillPreview(text, draftLength);
    if (_preview == next) return true;
    _preview = next;
    onPreview?.call();
    return true;
  }

  @override
  Future<bool> clearComposingText(String sessionId) =>
      setComposingText(sessionId, '');

  @override
  Future<bool> commitText(
    String sessionId,
    String text, {
    bool recovery = false,
  }) async {
    final insertion = _insertion;
    if (!_owns(sessionId) ||
        _committed ||
        (insertion == null && id != withoutField) ||
        text.length > LiveTranscriptionLimits.maximumTranscriptCharacters ||
        text.trim().isEmpty ||
        text.contains('\u0000')) {
      return false;
    }
    _committed = true;
    // An interrupted stream may still have a useful draft.
    // Only an explicit confirmation may send it to the current selection.
    final result = insertion == null || recovery
        ? InsertionResult.notSent
        : await insertion.insert(() => text, clipboard: clipboard);
    _preview = '';
    if (_revoked) return false;
    if (result == InsertionResult.notSent) {
      _pending = (text: text, draft: recovery);
    }
    return result != InsertionResult.uncertain;
  }

  @override
  Future<int> deleteBackward(String sessionId) async => 0;

  @override
  Future<bool> switchToPreviousInputMethod() async => false;

  Future<void> close() async {
    revoke();
    try {
      await stopRecording(id);
    } finally {
      await _events.close();
      await _recorder?.dispose();
    }
  }
}
