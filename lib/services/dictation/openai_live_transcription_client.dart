import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../data/catalog/dictation_mode.dart';
import '../../data/catalog/dictation_plan.dart';
import '../../data/models/speech_preferences.dart';
import '../remote/transcription_prompt.dart';
import 'live_failure_classifier.dart';
import 'live_socket.dart';
import 'live_transcription.dart';
import 'setup_rejection.dart';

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
  final Duration _finalizationTimeout;
  final Map<String, StringBuffer> _partials = {};
  final _completed = <String>{};
  final _seenDeltas = <String>{};
  bool _sentAudio = false;
  String? _committedItemId;
  int _partialCharacters = 0;
  bool _audioPending = false;
  final _turn = _SpeechTurn();
  bool _awaitingCommit = false;
  int _commitSequence = 0;
  String? _commitEventId;
  Completer<void>? _finalization;
  Future<void>? _finishing;

  @override
  Future<void> connect() => connectWithSetup(
    Uri.parse('wss://api.openai.com/v1/realtime?intent=transcription'),
    {'Authorization': 'Bearer ${_config.apiKey}'},
    _sessionUpdate(),
  );

  @override
  void addAudio(Uint8List pcm) {
    if (activeSocket == null || pcm.isEmpty || isClosed) return;
    _audioPending = true;
    _sentAudio = true;
    send({'type': 'input_audio_buffer.append', 'audio': base64Encode(pcm)});
    // Even continuous transcription corrects its draft only on commit.
    // Finalize at a speech pause while later audio keeps streaming.
    if (_turn.add(pcm, _config.sampleRate) && _finishing == null) {
      unawaited(_commitWhileRecording());
    }
  }

  Future<void> _commitWhileRecording() async {
    try {
      await _commit();
    } on TimeoutException {
      if (!isClosed) failSetupOrEmit('connection_timeout');
    } on LiveConnectionException {
      // The socket has already notified the controller.
    }
  }

  @override
  Future<void> finish() async {
    // The last samples can arrive while a previous turn is being transcribed.
    final previous = _finishing;
    if (previous != null) await previous;
    if (_audioPending) await _commit();
  }

  Future<void> _commit() {
    if (_finishing case final pending?) return pending;
    if (isClosed || activeSocket == null || !_audioPending) {
      return Future.value();
    }
    _audioPending = false;
    _turn.reset();
    _awaitingCommit = true;
    final completion = _finalization = Completer<void>();
    _commitEventId = 'finish-${++_commitSequence}';
    final finishing = _finishing = completion.future
        .timeout(_finalizationTimeout)
        .whenComplete(() {
          _finalization = null;
          _finishing = null;
          _awaitingCommit = false;
          _committedItemId = null;
        });
    send({'type': 'input_audio_buffer.commit', 'event_id': _commitEventId});
    return finishing;
  }

  Map<String, Object> _sessionUpdate() {
    final continuous = _config.mode == DictationMode.live;
    final keywords = RegExp(r'^gpt-(?:live-)?transcribe(?:-|$)')
        .hasMatch(_config.modelId);
    final language = _config.languageCode;
    final words = _config.speech.words;
    final transcription = <String, Object>{
      'model': _config.modelId,
      if (continuous) 'delay': 'low',
      if (language != null)
        if (keywords) 'languages': [language] else 'language': language,
      if (keywords && words.isNotEmpty) 'keywords': words,
      'prompt': ?_context(words, keywords),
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

  String? _context(List<String> words, bool keywords) {
    final id = _config.modelId;
    final spelling = spellingPrompt(id, words);
    final freeText =
        keywords ||
        (id.startsWith('gpt-4o-') &&
            id.contains('transcribe') &&
            !id.contains('diarize'));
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
    if (!_awaitingCommit || _completed.contains(itemId)) return;
    _committedItemId = itemId as String;
    // With server VAD disabled, the next acknowledgement is our manual commit.
    _awaitingCommit = false;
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
    if (delta.isEmpty || _completed.contains(itemId)) return;
    final event = message['event_id'];
    if (_validItemId(event) && !_remember(_seenDeltas, event as String)) return;
    _config.observed?.call(DictationFeature.partial);
    if (!_awaitingCommit && itemId != _committedItemId && _audioPending) {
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
    if (_committedItemId != null && itemId != _committedItemId) return;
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
    if (itemId != _committedItemId) return;
    _remember(_completed, itemId as String);
    final partial = _partials.remove(itemId);
    if (partial != null) _partialCharacters -= partial.length;
    _committedItemId = null;
    final normalizedTranscript = transcript.trim();
    _config.observed?.call(DictationFeature.finalText);
    if (partial != null &&
        !normalizedTranscript.startsWith(partial.toString().trim())) {
      _config.observed?.call(DictationFeature.correction);
    }
    if (normalizedTranscript.isNotEmpty) {
      emit(LiveTranscriptionFinal(normalizedTranscript));
    } else if (partial != null) {
      emit(const LiveTranscriptionPartial(''));
    }
    if (_partials.isNotEmpty) {
      emit(LiveTranscriptionPartial(_partials.values.last.toString()));
    }
    _completeFinalization();
  }

  bool _remember(Set<String> ids, String id) {
    if (!ids.add(id)) return false;
    if (ids.length > 512) ids.remove(ids.first);
    return true;
  }

  void _completeFinalization() {
    final completion = _finalization;
    if (completion != null && !completion.isCompleted) {
      completion.complete();
    }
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
      final eventId = error['event_id'];
      if (_awaitingCommit && (eventId == null || eventId == _commitEventId)) {
        _awaitingCommit = false;
        _completeFinalization();
      }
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

  void _failFinalization(String code) {
    final completion = _finalization;
    if (completion != null && !completion.isCompleted) {
      completion.completeError(LiveConnectionException(code));
    }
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
    _committedItemId = null;
    _audioPending = false;
    _failFinalization('connection_cancelled');
  }
}

/// Manual turns keep server acknowledgements ordered. Prefer a speech pause,
/// but bound uninterrupted dictation so interim text still reaches the IME.
final class _SpeechTurn {
  int _bytes = 0;
  int _quietBytes = 0;
  bool _speech = false;

  bool add(Uint8List pcm, int rate) {
    _bytes += pcm.length;
    final samples = ByteData.sublistView(pcm);
    var quiet = true;
    for (var i = 0; i + 1 < pcm.length; i += 16) {
      if (samples.getInt16(i, Endian.little).abs() > 420) {
        quiet = false;
        break;
      }
    }
    _speech = _speech || !quiet;
    _quietBytes = quiet ? _quietBytes + pcm.length : 0;
    final second = rate * 2;
    return (_speech && _bytes >= second && _quietBytes >= second ~/ 3) ||
        _bytes >= second * 12;
  }

  void reset() {
    _bytes = 0;
    _quietBytes = 0;
    _speech = false;
  }
}
