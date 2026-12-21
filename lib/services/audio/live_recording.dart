import 'dart:async';
import 'dart:io';
import 'dart:math' show min;

import '../../data/catalog/dictation_mode.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/speech_preferences.dart';
import '../../data/models/transcript_note.dart';
import '../../data/models/transcription_result.dart';
import '../dictation/google_live_transcription_client.dart';
import '../dictation/live_transcription.dart';
import '../dictation/live_transcription_client_factory.dart';
import 'pcm_rate_converter.dart';
import 'recording_limits.dart';
import 'recording_tail.dart';

/// No credentials or file handles survive the handoff. Only a confirmed live
/// prefix can be followed by a file upload without an explicit retry.
final class RecordingTranscript {
  const RecordingTranscript(
    this.settings,
    this.speech,
    this.result, {
    this.noSpeech = false,
    this.tail,
  });

  final AppSettings settings;
  final SpeechPreferences speech;
  final TranscriptionResult? result;
  final bool noSpeech;
  final RecordingTail? tail;

  bool get needsFileRetry => result == null && tail == null;

  String get model => DictationMode.modelFor(
    settings.asrProvider,
    settings.asrModelId(settings.asrProvider),
  );
}

/// Follows the app's own open WAV. Never opens a second microphone and never
/// replays audio after uncertain delivery. The native writer owns the file.
final class LiveRecording {
  LiveRecording(
    this.path,
    this.settings,
    this.speech,
    Future<String?> key, {
    LiveTranscriptionClientFactory create = createLiveTranscriptionClient,
  }) {
    _pending = _start(key, create);
  }

  final String path;
  final AppSettings settings;
  final SpeechPreferences speech;
  late Future<void> _pending;
  RandomAccessFile? _reader;
  Future<void>? _readerDone;
  LiveTranscriptionClient? _client;
  StreamSubscription<LiveTranscriptionEvent>? _events;
  late final PcmRateConverter _converter;
  final _text = StringBuffer();
  Timer? _timer;
  Timer? _deadline;
  int _position = RecordingLimits.headerBytes;
  int? _completedLength;
  bool _closed = false;
  Future<String?>? _prefix;
  static final _ceiling =
      RecordingLimits.headerBytes +
      LiveTranscriptionLimits.maximumPcmBytes(16000);
  bool _draft = false;
  late final bool _snapshots;
  Future<void>? _closing;

  static bool supported(AppSettings settings, SpeechPreferences speech) {
    final provider = settings.asrProvider;
    final id = settings.asrModelId(provider);
    return speech.streamsRecording((provider: provider, modelId: id)) &&
        DictationMode.forModel(provider, id).streamsAudio;
  }

  Future<void> _start(
    Future<String?> key,
    LiveTranscriptionClientFactory create,
  ) async {
    try {
      final token = await key;
      if (_closed) return;
      if (token == null ||
          token.trim().isEmpty ||
          !supported(settings, speech)) {
        throw StateError('Unavailable recording route');
      }
      final provider = settings.asrProvider;
      final config = LiveTranscriptionConfig(
        provider: provider,
        modelId: settings.asrModelId(provider),
        credentials: DictationCredentials(token),
        languageCode: LiveDictationModelCatalog.languageCodeFor(
          provider,
          settings.transcriptionLanguage,
        ),
        speech: speech.copyWith(
          cleanup: speech.cleanup.copyWith(dictation: speech.recordings),
          format: speech.recognitionFormat(speech.recordings),
        ),
      );
      _snapshots = config.smartTranscript;
      _converter = PcmRateConverter(16000, config.sampleRate);
      final client = _client = create(config);
      _events = client.events.listen(
        _receive,
        onError: (Object _) => _fail(),
        onDone: _fail,
      );
      _deadline = Timer(LiveTranscriptionLimits.maximumSessionDuration, _limit);
      await client.connect();
      // The writer is already running. Send its backlog immediately, unless
      // stop has claimed the final read with header validation.
      if (_closed || _prefix != null) return;
      await _read();
      _schedule();
    } on Object {
      _fail();
    }
  }

  void _receive(LiveTranscriptionEvent event) {
    if (_closed) return;
    switch (event) {
      case LiveTranscriptionReady():
        break;
      case LiveTranscriptionPartial(:final text, :final following):
        _draft = text.isNotEmpty || following.isNotEmpty;
      case LiveTranscriptionFinal(:final text):
        _draft = false;
        // A spoken edit can shorten the whole recording or clear it.
        if (_snapshots) _text.clear();
        final part = text.trim();
        if (part.isEmpty) return;
        final separate =
            _text.isNotEmpty && !RegExp(r'^[.,!?;:]').hasMatch(part);
        if (_text.length + part.length + (separate ? 1 : 0) >
            LiveTranscriptionLimits.maximumTranscriptCharacters) {
          return _fail();
        }
        if (separate) _text.write(' ');
        _text.write(part);
      case LiveTranscriptionDisconnected() || LiveTranscriptionFailure():
        _fail();
    }
  }

  void _schedule() {
    if (_closed || _prefix != null) return;
    if (_position == _ceiling) return _limit();
    _timer = Timer(const Duration(milliseconds: 100), () {
      _pending = _read().then(
        (_) => _schedule(),
        onError: (Object _) => _fail(),
      );
    });
  }

  Future<void> _read({bool complete = false}) async {
    if (_closed) return;
    // Reads are serialized. The file cursor already points at the first
    // unsent sample, even if the writer paused or only wrote half a sample.
    final first = _reader == null;
    final reader = _reader ??= await File(path).open();
    if (complete) {
      if (!first) await reader.setPosition(0);
      _completedLength = await RecordingTail.completedLength(
        reader,
        RecordingLimits.fromSettings(settings),
      );
      if (_position != RecordingLimits.headerBytes) {
        await reader.setPosition(_position);
      }
    } else if (first) {
      await reader.setPosition(_position);
    }
    final end = min(_completedLength ?? (await reader.length()) & ~1, _ceiling);
    if (end < _position ||
        end - _position > RecordingLimits.bytesPerSecond * 15) {
      throw const FormatException();
    }
    while (!_closed && _position < end) {
      final count = (end - _position).clamp(0, 6400);
      final data = await reader.read(count);
      if (_closed) return;
      if (data.length != count) throw const FormatException();
      final client = _client!;
      client.addAudio(_converter.convert(data));
      _position += count;
      await drainLiveAudio(client);
    }
  }

  // Stop, transport failure and cancellation can overlap. Exactly one
  // owner waits out the in-flight read and closes the handle before handoff.
  Future<void> _finishReading({required bool drain}) async {
    try {
      await _pending;
      if (drain && !_closed) await _read(complete: true);
    } finally {
      await _reader?.close();
      _reader = null;
    }
  }

  // Wall time can run out while paused. End only the socket, keeping the
  // exact source position reached by the last in-flight read.
  void _limit() {
    _prefix ??= _seal(drain: false);
  }

  Future<String?> _seal({required bool drain}) async {
    _deadline?.cancel();
    _timer?.cancel();
    try {
      await (_readerDone ??= _finishReading(drain: drain));
      if (!_closed) await _client!.finish();
      final client = _client;
      if (_closed ||
          _draft ||
          client is GoogleLiveTranscriptionClient &&
              !client.recordingConfirmed) {
        return null;
      }
      return _text.toString();
    } on Object {
      return null;
    } finally {
      unawaited(_close().catchError((Object _) {}));
    }
  }

  /// The writer has closed. Start the final drain even if the recording
  /// overlay has not yet been handed off to the processing route.
  void endInput() {
    _prefix ??= _seal(drain: true);
  }

  Future<RecordingTranscript> finish() async {
    endInput();
    final text = await _prefix;
    final failed = RecordingTranscript(settings, speech, null);
    if (text == null) return failed;
    try {
      final tail = _position == _completedLength
          ? null
          : await RecordingTail.inspect(
              path,
              _position,
              RecordingLimits.fromSettings(settings),
            );
      final result = text.isEmpty
          ? null
          : TranscriptionResult(
              text: text,
              segments: [TranscriptLine(text: text)],
            );
      return RecordingTranscript(
        settings,
        speech,
        result,
        tail: tail,
        noSpeech: result == null && tail == null,
      );
    } on Object {
      return failed;
    }
  }

  void _fail() => unawaited(_close());

  Future<void> cancel() async {
    await _close();
    await _pending;
    await _prefix;
  }

  Future<void> _close() => _closing ??= _shutdown();

  Future<void> _shutdown() async {
    _closed = true;
    _timer?.cancel();
    _deadline?.cancel();
    _text.clear();
    final events = _events;
    final client = _client;
    _events = null;
    _client = null;
    await Future.wait([
      (_readerDone ??= _finishReading(drain: false)).catchError((Object _) {}),
      if (events != null) events.cancel(),
      if (client != null) client.close().catchError((Object _) {}),
    ]);
  }
}
