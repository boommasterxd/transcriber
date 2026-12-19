import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../data/catalog/dictation_mode.dart';
import '../../data/catalog/dictation_plan.dart';
import '../../data/models/speech_preferences.dart';
import '../remote/transcription_prompt.dart';
import 'dictation_timing.dart';
import 'live_failure_classifier.dart';
import 'live_socket.dart';
import 'live_transcription.dart';
import 'setup_rejection.dart';
import 'speech_activity.dart';

part 'openai_live_turns.dart';

/// OpenAI Realtime transcription client using header-based BYOK authentication.
final class OpenAiLiveTranscriptionClient
    extends LiveSocketTranscriptionClient {
  factory OpenAiLiveTranscriptionClient(
    LiveTranscriptionConfig config, {
    LiveSocketConnector connector = connectLiveSocket,
    Duration connectionTimeout = const Duration(seconds: 10),
    Duration closeTimeout = const Duration(seconds: 2),
    Duration finalizationTimeout = const Duration(seconds: 4),
  }) => OpenAiLiveTranscriptionClient._(
    config,
    connector,
    connectionTimeout,
    closeTimeout,
    finalizationTimeout,
  );

  OpenAiLiveTranscriptionClient._(
    this._config,
    LiveSocketConnector connector,
    Duration connectionTimeout,
    Duration closeTimeout,
    this._finalizationTimeout,
  ) : super(
        connector,
        connectionTimeout: connectionTimeout,
        closeTimeout: closeTimeout,
      );

  final LiveTranscriptionConfig _config;
  static final _audio = LiveAudioEnvelope(
    '{"type":"input_audio_buffer.append","audio":"',
    '"}',
  );
  final Duration _finalizationTimeout;
  final Map<String, StringBuffer> _partials = {};
  final _completed = <String>{};
  final _seenDeltas = <String>{};
  bool _sentAudio = false;
  bool _confirmedText = false;
  final _commits = <_ManualTurn>[];
  ({String id, String text})? _earlyTranscript;
  int _partialCharacters = 0;
  bool _audioPending = false;
  final _turn = _SpeechTurn();
  bool _stopping = false;
  int _commitSequence = 0;
  Completer<void>? _finalization;

  @override
  Future<void> connect() => connectWithSetup(
    Uri.parse('wss://api.openai.com/v1/realtime?intent=transcription'),
    {'Authorization': 'Bearer ${_config.apiKey}'},
    _sessionUpdate(),
  );

  @override
  void addAudio(Uint8List pcm) {
    if (activeSocket == null || pcm.isEmpty || isClosed || _stopping) return;
    _audioPending = true;
    _sentAudio = true;
    sendAudio(_audio, pcm);
    // Even continuous transcription corrects its draft only on commit.
    // Finalize at a speech pause while later audio keeps streaming.
    if (_turn.add(pcm, _config.sampleRate) && _commits.isEmpty) {
      unawaited(_commitWhileRecording());
    }
  }

  Future<void> _commitWhileRecording() async {
    try {
      await _commit();
    } on TimeoutException {
      if (!isClosed && !_stopping) failSetupOrEmit('connection_timeout');
    } on LiveConnectionException {
      // The socket has already notified the controller.
    }
  }

  @override
  Future<void> finish() => DictationTiming.transcription.measure(_finish);

  bool get _canDeferSilence => _turn.digitalSilence && _partials.isEmpty;

  Future<void> _finish() async {
    // A silent suffix cannot extend an already confirmed transcript. Never
    // skip an outstanding turn, draft, or even a single non-zero sample.
    if (_commits.isEmpty &&
        _canDeferSilence &&
        (_confirmedText || _commitSequence == 0)) {
      return;
    }
    _stopping = true;
    try {
      await _commit();
      // Recheck after the pending turn. A late draft or an empty response
      // still needs a separate acknowledgement for the deferred buffer.
      if (_audioPending && (!_confirmedText || !_canDeferSilence)) {
        await _commit();
      }
    } finally {
      _stopping = false;
    }
  }

  Map<String, Object> _sessionUpdate() {
    final continuous = _config.mode == DictationMode.live;
    final keywords = TranscriptionHints.supportsKeywords(_config.modelId);
    final hints = TranscriptionHints(_config.languageCode);
    final languages = hints.languages;
    final speech = _config.speech;
    final words = speech.words;
    final transcription = <String, Object>{
      'model': _config.modelId,
      if (continuous) 'delay': 'low',
      if (languages.isNotEmpty)
        if (keywords) 'languages': languages else 'language': languages.first,
      if (keywords && words.isNotEmpty) 'keywords': words,
      'prompt': ?hints.openAiPrompt(
        _config.modelId,
        _context(words),
        format: speech.recognitionFormat(speech.dictation),
      ),
    };
    return {
      'type': 'session.update',
      'session': {
        'type': 'transcription',
        'audio': {
          'input': {
            'format': {'type': 'audio/pcm', 'rate': _config.sampleRate},
            'transcription': transcription,
            'turn_detection': null,
          },
        },
      },
    };
  }

  String? _context(List<String> words) {
    final id = _config.modelId;
    final spelling = spellingPrompt(id, words);
    final freeText = TranscriptionHints.supportsContext(id);
    if (!freeText || _config.speech.dictation != CleanupMode.automatic) {
      return spelling;
    }
    const style =
        'A clean, punctuated dictation in the original language, '
        'without filler words or false starts, retaining the final spoken '
        'correction, names, negations and numbers.';
    return spelling == null ? style : '$style Spellings: ${jsonEncode(words)}';
  }

  @override
  void handleSocketMessage(Object? raw) {
    if (isClosed) return;
    final message = decodeMessage(raw);
    if (message == null) return;
    final type = message['type'];
    if (message.containsKey('type') && type is! String) {
      rejectMalformedResponse();
      return;
    }
    if (type == 'session.updated') return _acknowledge(message['session']);
    if (type == 'error') return _handleError(message);
    if (configuring || !_sentAudio) return;
    switch (type) {
      case 'input_audio_buffer.committed':
        _handleCommitted(message);
      case 'conversation.item.input_audio_transcription.delta':
        _handleDelta(message);
      case 'conversation.item.input_audio_transcription.completed':
        _handleCompleted(message);
      case 'conversation.item.input_audio_transcription.failed':
        _handleError(message);
    }
  }

  void _acknowledge(Object? session) {
    if (!configuring) return;
    if (session == null && !_config.inspectSetup) {
      completeSetup();
      return;
    }
    if (session is! Map || session['type'] != 'transcription') {
      rejectMalformedResponse();
      return;
    }
    final audio = session['audio'];
    final input = audio is Map ? audio['input'] : null;
    final transcribe = input is Map ? input['transcription'] : null;
    if (input is! Map ||
        input['turn_detection'] != null ||
        transcribe is! Map ||
        transcribe['model'] != _config.modelId) {
      failSetupOrEmit('configuration_rejected');
      return;
    }
    completeSetup();
  }

  void _handleCommitted(Map<String, dynamic> message) {
    final itemId = message['item_id'];
    if (!_validItemId(itemId)) {
      rejectMalformedResponse();
      return;
    }
    _acknowledgeCommit(itemId as String);
  }

  bool _validItemId(Object? itemId) =>
      itemId is String &&
      itemId.isNotEmpty &&
      itemId.length <= LiveTranscriptionLimits.maximumItemIdCharacters;

  void _handleDelta(Map<String, dynamic> message) {
    final itemId = message['item_id'];
    final delta = message['delta'];
    if (!_validItemId(itemId) || delta is! String) {
      rejectMalformedResponse();
      return;
    }
    if (delta.isEmpty ||
        _completed.contains(itemId) ||
        _commits.any((turn) => turn.id == itemId && turn.text != null)) {
      return;
    }
    final event = message['event_id'];
    if (_validItemId(event) && !_remember(_seenDeltas, event as String)) return;
    _config.observed?.call(DictationFeature.partial);
    final first = _commits.firstOrNull?.id;
    if (_awaitingAck == null && itemId != first && _audioPending) {
      _config.observed?.call(DictationFeature.continuous);
    }
    if ((!_partials.containsKey(itemId) &&
            _partials.length >= LiveTranscriptionLimits.maximumPartialItems) ||
        _partialCharacters + delta.length >
            LiveTranscriptionLimits.maximumTranscriptCharacters) {
      rejectMalformedResponse();
      return;
    }
    final partial = _partials.putIfAbsent(itemId as String, StringBuffer.new)
      ..write(delta);
    _partialCharacters += delta.length;
    // A following turn can stream before the previous final arrives.
    // Keep its draft behind the pending edit instead of overwriting it.
    if (first != null && itemId != first) return;
    emit(LiveTranscriptionPartial(partial.toString()));
  }

  void _handleCompleted(Map<String, dynamic> message) {
    final itemId = message['item_id'];
    final transcript = message['transcript'];
    if (!_validItemId(itemId) ||
        transcript is! String ||
        transcript.length >
            LiveTranscriptionLimits.maximumTranscriptCharacters) {
      rejectMalformedResponse();
      return;
    }
    _receiveTranscript(itemId as String, transcript.trim());
  }

  void _publishTranscript(String itemId, String normalizedTranscript) {
    _remember(_completed, itemId);
    final partial = _partials.remove(itemId);
    if (partial != null) _partialCharacters -= partial.length;
    _config.observed?.call(DictationFeature.finalText);
    if (partial != null &&
        !normalizedTranscript.startsWith(partial.toString().trim())) {
      _config.observed?.call(DictationFeature.correction);
    }
    if (normalizedTranscript.isNotEmpty) {
      _confirmedText = true;
      emit(LiveTranscriptionFinal(normalizedTranscript));
    } else if (partial != null) {
      emit(const LiveTranscriptionPartial(''));
    }
  }

  bool _remember(Set<String> ids, String id) {
    if (!ids.add(id)) return false;
    if (ids.length > 512) ids.remove(ids.first);
    return true;
  }

  void _handleError(Map<String, dynamic> message) {
    final error = message['error'];
    if (error is! Map) {
      rejectMalformedResponse();
      return;
    }
    final rawCode = error['code'];
    final rawMessage = error['message'];
    if ((rawCode != null && rawCode is! String && rawCode is! num) ||
        (rawMessage != null && rawMessage is! String)) {
      rejectMalformedResponse();
      return;
    }
    final code = rawCode?.toString();
    if (code == 'input_audio_buffer_commit_empty') {
      _emptyCommit(error['event_id']);
      return;
    }
    final kind = error['type'];
    final invalid = kind == null || kind == 'invalid_request_error';
    final rejection = configuring && invalid
        ? setupRejection(
            code ?? error['type'],
            rawMessage,
            parameter: error['param'],
          )
        : null;
    final failure =
        rejection ?? classifyProviderFailure(code: code, message: rawMessage);
    failSetupOrEmit(failure);
    _failFinalization(failure);
  }

  @override
  void handleTransportFailure(String? code) {
    super.handleTransportFailure(code);
    _failFinalization(code ?? 'connection_failed');
  }

  @override
  void onClosing() {
    _partials.clear();
    _completed.clear();
    _seenDeltas.clear();
    _partialCharacters = 0;
    _audioPending = false;
    _failFinalization('connection_cancelled');
  }
}

/// Manual turns keep server acknowledgements ordered. Prefer a speech pause,
/// but bound uninterrupted dictation so interim text still reaches the IME.
final class _SpeechTurn {
  final _activity = SpeechActivity();
  int _bytes = 0;
  int _quietBytes = 0;
  bool _speech = false;
  bool digitalSilence = true;

  bool add(Uint8List pcm, int rate) {
    _bytes += pcm.length;
    final activity = _activity.classify(pcm, rate);
    if (activity != AudioActivity.silent) digitalSilence = false;
    final quiet = activity != AudioActivity.possibleSpeech;
    _speech = _speech || !quiet;
    _quietBytes = quiet ? _quietBytes + pcm.length : 0;
    final second = rate * 2;
    final pause = activity == AudioActivity.silent ? second ~/ 4 : second ~/ 3;
    return (_speech && _bytes >= second && _quietBytes >= pause) ||
        _bytes >= second * 12;
  }

  void reset() {
    _bytes = 0;
    _quietBytes = 0;
    _speech = false;
    digitalSilence = true;
  }
}
