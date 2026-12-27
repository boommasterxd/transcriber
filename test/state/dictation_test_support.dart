import 'dart:async';
import 'dart:typed_data';

import 'package:transcriber/services/dictation/dictation_platform.dart';
import 'package:transcriber/services/dictation/live_transcription.dart';

final class FakeDesktopPlatform extends FakeDictationPlatform
    implements PreviewOnlyPlatform {}

final class FakeDictationPlatform implements DictationPlatform {
  final screenRequests = <(String, bool)>[];

  @override
  Future<void> keepScreenOn(String sessionId, bool enabled) async {
    screenRequests.add((sessionId, enabled));
  }

  final controller = StreamController<DictationPlatformEvent>.broadcast();
  KeyboardEditorState currentEditor = const KeyboardEditorState(
    sessionId: 'editor-1',
    visible: true,
    supported: true,
    microphoneGranted: true,
  );
  final List<({String sessionId, int sampleRate})> starts = [];
  final List<({String sessionId, String text})> compositions = [];
  final List<({String sessionId, String text})> commits = [];
  bool recovering = false;
  final List<String> clears = [];
  final List<String> deletes = [];
  final List<String> stops = [];
  int pauseCount = 0;
  int resumeCount = 0;
  Completer<bool>? compositionGate;
  Completer<bool>? commitGate;
  Completer<bool>? stopGate;

  @override
  Stream<DictationPlatformEvent> get events => controller.stream;

  @override
  Future<KeyboardEditorState> editorState() async => currentEditor;

  @override
  Future<void> startRecording(String sessionId, int sampleRate) async {
    starts.add((sessionId: sessionId, sampleRate: sampleRate));
  }

  @override
  Future<void> pauseRecording(String sessionId) async => pauseCount++;

  @override
  Future<void> resumeRecording(String sessionId) async {
    resumeCount++;
  }

  @override
  Future<bool> stopRecording(String sessionId) async {
    stops.add(sessionId);
    if (stopGate case final gate?) return gate.future;
    return currentEditor.sessionId == sessionId;
  }

  @override
  Future<bool> setComposingText(
    String sessionId,
    String text, {
    int draftLength = 0,
  }) async {
    compositions.add((sessionId: sessionId, text: text));
    final gate = compositionGate;
    if (gate != null) return gate.future;
    return true;
  }

  @override
  Future<bool> commitText(
    String sessionId,
    String text, {
    bool recovery = false,
  }) async {
    recovering = recovery;
    commits.add((sessionId: sessionId, text: text));
    final gate = commitGate;
    if (gate != null) return gate.future;
    return true;
  }

  @override
  Future<bool> clearComposingText(String sessionId) async {
    clears.add(sessionId);
    return true;
  }

  @override
  Future<int> deleteBackward(String sessionId) async {
    deletes.add(sessionId);
    return 1;
  }

  @override
  Future<bool> switchToPreviousInputMethod() async => true;

  void emitAudio(List<int> bytes, {double level = 0.5}) {
    controller.add(
      DictationAudioChunk(
        sessionId: currentEditor.sessionId,
        pcm: Uint8List.fromList(bytes),
        level: level,
      ),
    );
  }

  void changeEditor(KeyboardEditorState editor) {
    currentEditor = editor;
    controller.add(DictationEditorChanged(editor));
  }

  Future<void> close() => controller.close();
}

final class FakeLiveTranscriptionClient implements LiveTranscriptionClient {
  final controller = StreamController<LiveTranscriptionEvent>.broadcast(
    sync: true,
  );
  final List<Uint8List> audio = [];
  final firstAudio = Completer<void>();
  Future<void>? connectionGate;
  bool closed = false;

  @override
  Stream<LiveTranscriptionEvent> get events => controller.stream;

  @override
  Future<void> connect() async {
    if (connectionGate case final gate?) await gate;
    controller.add(const LiveTranscriptionReady());
  }

  @override
  void addAudio(Uint8List pcm) {
    audio.add(Uint8List.fromList(pcm));
    if (!firstAudio.isCompleted) firstAudio.complete();
  }

  LiveTranscriptionEvent? onFinish;

  @override
  Future<void> finish() async {
    if (onFinish case final event?) controller.add(event);
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}
