import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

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
import 'wave_header.dart';

/// No credentials or file handles survive the handoff. A null result requires
/// a user-initiated retry, even if the provider returned some earlier segments.
final class RecordingTranscript {
  const RecordingTranscript(
    this.settings,
    this.speech,
    this.result, {
    this.noSpeech = false,
  });

  final AppSettings settings;
  final SpeechPreferences speech;
  final TranscriptionResult? result;
  final bool noSpeech;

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
  LiveTranscriptionClient? _client;
  StreamSubscription<LiveTranscriptionEvent>? _events;
  late final PcmRateConverter _converter;
  final _text = StringBuffer();
  Timer? _timer;
  Timer? _deadline;
  int _position = RecordingLimits.headerBytes;
  bool _closed = false;
  bool _finishing = false;
  bool _draft = false;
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
        speech: speech.copyWith(dictation: CleanupMode.off),
        requireFinalSegments: true,
      );
      _converter = PcmRateConverter(16000, config.sampleRate);
      final client = _client = create(config);
      _events = client.events.listen(
        _receive,
        onError: (Object _) => _fail(),
        onDone: _fail,
      );
      _deadline = Timer(LiveTranscriptionLimits.maximumSessionDuration, _fail);
      await client.connect();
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
      case LiveTranscriptionPartial(:final text):
        _draft = text.isNotEmpty;
      case LiveTranscriptionFinal(:final text):
        _draft = false;
        final part = text.trim();
        if (part.isEmpty) return;
        if (_text.length + part.length + 1 >
            LiveTranscriptionLimits.maximumTranscriptCharacters) {
          return _fail();
        }
        if (_text.isNotEmpty && !RegExp(r'^[.,!?;:]').hasMatch(part)) {
          _text.write(' ');
        }
        _text.write(part);
      case LiveTranscriptionDisconnected() || LiveTranscriptionFailure():
        _fail();
    }
  }

  void _schedule() {
    if (_closed || _finishing) return;
    _timer = Timer(const Duration(milliseconds: 100), () {
      _pending = _read(finalized: false)
          .then((_) => _schedule(), onError: (Object _) => _fail());
    });
  }

  Future<void> _read({required bool finalized}) async {
    if (_closed) return;
    final reader = await File(path).open();
    try {
      final size = await reader.length();
      if (finalized) {
        final header = await reader.read(RecordingLimits.headerBytes);
        if (waveDuration(header, size) == null ||
            ByteData.sublistView(header).getUint32(24, Endian.little) !=
                16000) {
          throw const FormatException();
        }
      }
      final end = size & ~1;
      if (end < _position ||
          end - _position > RecordingLimits.bytesPerSecond * 15 ||
          end >
              RecordingLimits.headerBytes +
                  LiveTranscriptionLimits.maximumPcmBytes(16000)) {
        throw const FormatException();
      }
      await reader.setPosition(_position);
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
    } finally {
      await reader.close();
    }
  }

  Future<RecordingTranscript> finish() async {
    _finishing = true;
    _timer?.cancel();
    TranscriptionResult? result;
    var noSpeech = false;
    try {
      await _pending;
      if (!_closed) await _read(finalized: true);
      if (!_closed) await _client!.finish();
      final client = _client;
      final confirmed =
          client is! GoogleLiveTranscriptionClient || client.recordingConfirmed;
      noSpeech = !_closed && confirmed && !_draft && _text.isEmpty;
      if (!_closed && confirmed && !_draft && _text.isNotEmpty) {
        final text = _text.toString();
        result = TranscriptionResult(
          text: text,
          segments: [TranscriptLine(text: text)],
        );
      }
    } on Object {
      // A partial transcript must never stand in for the whole recording.
    } finally {
      await cancel();
    }
    return RecordingTranscript(settings, speech, result, noSpeech: noSpeech);
  }

  void _fail() => unawaited(_close());

  Future<void> cancel() async {
    await _close();
    await _pending;
  }

  Future<void> _close() => _closing ??= _shutdown();

  Future<void> _shutdown() async {
    _closed = true;
    _timer?.cancel();
    _deadline?.cancel();
    _text.clear();
    await _events?.cancel();
    await _client?.close().catchError((Object _) {});
    _client = null;
  }
}
