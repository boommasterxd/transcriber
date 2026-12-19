import 'dart:async';
import 'dart:typed_data';

import '../../data/catalog/dictation_plan.dart';
import '../remote/transcription_prompt.dart';
import 'dictation_timing.dart';
import 'live_failure_classifier.dart';
import 'live_socket.dart';
import 'live_transcription.dart';
import 'setup_rejection.dart';
import 'speech_activity.dart';

/// Gemini Live transcription client with the API key in a handshake header.
final class GoogleLiveTranscriptionClient
    extends LiveSocketTranscriptionClient {
  factory GoogleLiveTranscriptionClient(
    LiveTranscriptionConfig config, {
    LiveSocketConnector connector = connectLiveSocket,
    Duration connectionTimeout = const Duration(seconds: 10),
    Duration closeTimeout = const Duration(seconds: 2),
  }) => GoogleLiveTranscriptionClient._(
    config,
    connector,
    connectionTimeout,
    closeTimeout,
  );

  GoogleLiveTranscriptionClient._(
    this._config,
    LiveSocketConnector connector,
    Duration connectionTimeout,
    Duration closeTimeout,
  ) : super(
        connector,
        connectionTimeout: connectionTimeout,
        closeTimeout: closeTimeout,
      );

  final LiveTranscriptionConfig _config;
  late final _audio = LiveAudioEnvelope(
    '{"realtimeInput":{"audio":{"data":"',
    '","mimeType":"audio/pcm;rate=${_config.sampleRate}"}}}',
  );
  String _previous = '';
  String _draft = '';
  bool _draftCoversTail = false;
  final _activity = SpeechActivity();
  bool _sentAudio = false;
  bool _silentInput = true;
  bool _backgroundOnly = true;
  bool _idleBoundary = false;
  final _sinceSpeech = Stopwatch();
  int? _responseMs;
  bool _finishing = false;
  _AudioAfterFinal _tail = _AudioAfterFinal.unconfirmed;
  int _quietBytes = 0;
  int _learningBytes = 0;
  bool _turnComplete = false;
  bool _processing = false;
  bool _finalAtStop = false;
  bool _disconnected = false;
  Completer<void>? _response;
  Timer? _revisionTimer;
  final _finishClock = Stopwatch();
  Duration _revisionDue = Duration.zero;

  @override
  Future<void> connect() => connectWithSetup(liveUri, {
    'x-goog-api-key': _config.apiKey,
  }, _setupMessage());

  @override
  void addAudio(Uint8List pcm) {
    if (activeSocket == null || pcm.isEmpty || isClosed || _finishing) return;
    _sentAudio = true;
    _observeTail(pcm);
    sendAudio(_audio, pcm);
  }

  void _observeTail(Uint8List pcm) {
    final activity = _activity.classify(pcm, _config.sampleRate);
    _idleBoundary = false;
    if (activity != AudioActivity.silent) _silentInput = false;
    if (activity == AudioActivity.possibleSpeech) {
      _backgroundOnly = false;
      _draftCoversTail = false;
      _sinceSpeech
        ..reset()
        ..start();
    }
    if (_tail == _AudioAfterFinal.unconfirmed) return;
    if (_learningBytes > 0 || activity == AudioActivity.possibleSpeech) {
      _learningBytes += pcm.length;
      if (_learningBytes > _activity.stationarySamples * 2) {
        _tail = _AudioAfterFinal.unconfirmed;
        _turnComplete = false;
        return;
      }
      // A new steady noise floor needs several frames to identify. Until
      // confirmed, treat the whole run as potential speech.
      if (activity != AudioActivity.background) return;
      _quietBytes += _learningBytes;
      _learningBytes = 0;
    } else {
      _quietBytes += pcm.length;
    }
    _tail = _tail.include(activity);
  }

  @override
  Future<void> finish() => DictationTiming.transcription.measure(_finish);

  Future<void> _finish() async {
    if (isClosed || activeSocket == null) return;
    _finishing = true;
    const limit = Duration(seconds: 4);
    _finishClock
      ..reset()
      ..start();
    send({
      'realtimeInput': {'audioStreamEnd': true},
    });
    await writesDrained.timeout(limit);
    if (isClosed || _disconnected) return;
    // A final can arrive while the end marker is in flight, before _response
    // exists. As after the drain, a newer draft or ongoing work takes priority.
    if ((_turnComplete || _finalAtStop) && _fullySettled) return;
    final response = _response = Completer<void>();
    _allowRevision();
    try {
      await response.future.timeout(
        limit - _finishClock.elapsed,
        onTimeout: () {},
      );
    } finally {
      _revisionTimer?.cancel();
      _revisionTimer = null;
      _response = null;
    }
  }

  // Only count quiet time while the server is no longer processing. A slow
  // setup exchange suggests the end marker may also take longer to round-trip.
  void _allowRevision() {
    if (_response == null) return;
    if (_silentInput && !_processing) {
      _settleWithin(const Duration(milliseconds: 150));
      return;
    }
    // Only shorten an empty first turn after an explicit idle boundary.
    // Never use the noise classification to confirm a recording or a draft.
    if (_backgroundOnly && _idleBoundary && !_processing) {
      _settleWithin(const Duration(milliseconds: 550));
      return;
    }
    if (!_hasConfirmation) {
      // Only an editable SMART draft can survive finish without a final.
      // Allow a late correction after the server boundary. Never promote
      // the draft to a confirmed segment or shorten a pending audio turn.
      if (_draftCoversTail && _turnComplete && !_processing) {
        _settleWithin(const Duration(milliseconds: 1200));
        return;
      }
      _revisionTimer?.cancel();
      _revisionTimer = null;
      return;
    }
    // Count only quiet PCM following the latest authoritative transcript.
    // Never discount a pending draft, speech or an unfinished server turn.
    final silence = _tail == _AudioAfterFinal.silence;
    final minimum = _turnComplete && silence ? 250 : 550;
    // A completed speech turn is a better latency sample than a cold
    // handshake. Keep the setup budget while a boundary is missing.
    final estimate = _turnComplete ? _responseMs : null;
    final budget = ((estimate ?? setupTime.inMilliseconds) * 2 + 150).clamp(
      minimum,
      1200,
    );
    final quietMs = _quietBytes * 500 ~/ _config.sampleRate;
    final ms = _turnComplete && quietMs >= (silence ? 250 : 400)
        ? (budget - quietMs).clamp(silence ? 150 : 250, budget)
        : budget;
    _settleWithin(Duration(milliseconds: ms));
  }

  // A boundary arriving after stop can shorten the provisional wait. Repeated
  // status updates must never push the existing deadline further out.
  void _settleWithin(Duration remaining) {
    final due = _finishClock.elapsed + remaining;
    if (_revisionTimer != null && due >= _revisionDue) return;
    _revisionDue = due;
    _revisionTimer?.cancel();
    _revisionTimer = Timer(remaining, _complete);
  }

  /// A file replacement must never consume a timed-out partial transcript.
  bool get recordingConfirmed =>
      !_disconnected && (_hasConfirmation || (_silentInput && !_processing));

  bool get _hasConfirmation => !_processing && !_needsFinal;

  bool get _needsFinal =>
      _learningBytes != 0 || _tail == _AudioAfterFinal.unconfirmed;

  bool get _fullySettled => _hasConfirmation && _tail == _AudioAfterFinal.none;

  void _complete() {
    _response?.complete();
    _response = null;
  }

  @override
  void onClosing() => _complete();

  @override
  void handleTransportFailure(String? code) {
    _disconnected = true;
    super.handleTransportFailure(code);
    _complete();
  }

  Map<String, Object> _setupMessage() {
    final languageCodes = TranscriptionHints(_config.languageCode).googleCodes;
    return {
      'setup': {
        'model': 'models/${_config.modelId}',
        'generationConfig': {
          'responseModalities': ['TEXT'],
        },
        'inputAudioTranscription': {
          'languageCodes': languageCodes,
          'mode': _config.smartTranscript ? 'SMART' : 'VERBATIM',
          if (_config.speech.words.isNotEmpty)
            'customVocabulary': _config.speech.words,
        },
      },
    };
  }

  @override
  void handleSocketMessage(Object? raw) {
    if (isClosed) return;
    final message = decodeMessage(raw);
    if (message == null) return;
    if (message.containsKey('error')) {
      _handleProviderError(message);
      return;
    }
    if (message.containsKey('setupComplete')) {
      _handleSetupComplete(message);
      return;
    }
    if (configuring || (!_sentAudio && !_finishing)) return;
    _handleServerContent(message);
  }

  void _handleSetupComplete(Map<String, dynamic> message) {
    if (message['setupComplete'] is! Map) {
      rejectMalformedResponse();
      return;
    }
    completeSetup();
  }

  void _handleProviderError(Map<String, dynamic> message) {
    final error = message['error'];
    if (error is! Map) {
      rejectMalformedResponse();
      return;
    }
    final code = error['code'];
    final detail = error['message'];
    if ((code != null && code is! String && code is! num) ||
        (detail != null && detail is! String)) {
      rejectMalformedResponse();
      return;
    }
    final status = error['status'];
    final refused =
        configuring && (status == null || status == 'INVALID_ARGUMENT')
        ? setupRejection(code ?? status, detail)
        : null;
    failSetupOrEmit(
      refused ?? classifyProviderFailure(code: code, message: detail),
    );
  }

  void _handleServerContent(Map<String, dynamic> message) {
    if (!message.containsKey('serverContent')) return;
    final content = message['serverContent'];
    if (content is! Map<String, dynamic>) {
      rejectMalformedResponse();
      return;
    }
    if (content.containsKey('turnComplete') &&
        content['turnComplete'] is! bool) {
      rejectMalformedResponse();
      return;
    }
    final complete = content['turnComplete'] == true;
    final wasProcessing = _processing;
    if (complete || content.containsKey('interactionStatus')) {
      _processing = content['interactionStatus'] == 'IN_PROGRESS';
      _idleBoundary = complete && content['interactionStatus'] == 'IDLE';
    }
    if (!_emitTranscript(content, 'interimInputTranscription', partial: true)) {
      return;
    }
    if (!_emitTranscript(content, 'inputTranscription', partial: false)) {
      return;
    }
    // A turn boundary may precede the corresponding input transcript.
    if (complete && !_processing) {
      _turnComplete = true;
      if (_fullySettled || !_sentAudio) _complete();
    } else if (wasProcessing &&
        content['interactionStatus'] == 'IDLE' &&
        _fullySettled) {
      // The final transcript and the end of processing can arrive separately.
      // IDLE alone is never confirmation of a draft or of additional audio.
      _complete();
    }
    if (_finishing) _allowRevision();
  }

  bool _emitTranscript(
    Map<String, dynamic> content,
    String key, {
    required bool partial,
  }) {
    if (!content.containsKey(key)) return true;
    final value = content[key];
    if (value is! Map) {
      rejectMalformedResponse();
      return false;
    }
    // The API omits text when a spoken edit clears the whole document.
    final snapshot = !partial && _config.smartTranscript;
    final rawText = snapshot && !value.containsKey('text') ? '' : value['text'];
    if (rawText is! String ||
        rawText.length > LiveTranscriptionLimits.maximumTranscriptCharacters) {
      rejectMalformedResponse();
      return false;
    }
    final text = rawText.trim();
    if (text.isEmpty && !snapshot) return true;
    // At stop a replay of the preceding SMART document can precede the
    // updated one. It says nothing new about the visible next segment.
    // Changed snapshots, including explicit clears, remain authoritative.
    final replay =
        snapshot && _finishing && text.isNotEmpty && text == _previous;
    if (replay && _draft.isNotEmpty) return true;
    _publish(text, partial, replay: replay);
    return true;
  }

  void _publish(String text, bool partial, {required bool replay}) {
    // An earlier final may arrive while the last spoken frame is still in
    // the sender queue. Keep that text but don't let it confirm unsent speech.
    final pendingSpeech = _needsFinal && hasQueuedWrites;
    _finalAtStop = _finishing && !partial && !hasQueuedWrites;
    _draftCoversTail = partial && _config.smartTranscript && !pendingSpeech;
    _silentInput = false;
    _backgroundOnly = false;
    if (!partial && !pendingSpeech && _sinceSpeech.isRunning) {
      final elapsed = _sinceSpeech.elapsedMilliseconds;
      _sinceSpeech.stop();
      if (elapsed > 0) _responseMs = elapsed;
    }
    _tail = _afterTranscript(partial || pendingSpeech, replay);
    _learningBytes = 0;
    _quietBytes = 0;
    if (partial) {
      // A newer draft must not inherit a preceding final's short deadline.
      _turnComplete = false;
      _revisionTimer?.cancel();
      _revisionTimer = null;
    }
    _observe(text, partial);
    emit(
      partial ? LiveTranscriptionPartial(text) : LiveTranscriptionFinal(text),
    );
    if (_fullySettled) _complete();
  }

  _AudioAfterFinal _afterTranscript(bool outstanding, bool replay) {
    if (outstanding) return _AudioAfterFinal.unconfirmed;
    // Speech can precede its first draft. Keep the normal revision window
    // across repeated snapshots, even if the end marker has just drained.
    if (replay && (_needsFinal || _tail == _AudioAfterFinal.replayed)) {
      return _AudioAfterFinal.replayed;
    }
    return _AudioAfterFinal.none;
  }

  void _observe(String text, bool partial) {
    final record = _config.observed;
    if (partial) {
      _draft = text;
      record?.call(DictationFeature.partial);
      if (!_finishing) record?.call(DictationFeature.continuous);
      return;
    }
    record?.call(DictationFeature.finalText);
    final revised = !text.startsWith(_previous);
    final suffix = revised ? '' : text.substring(_previous.length).trimLeft();
    if (_config.smartTranscript && (revised || !suffix.startsWith(_draft))) {
      record?.call(DictationFeature.correction);
    }
    _draft = '';
    _previous = text;
  }

  static final Uri liveUri = Uri.parse(
    'wss://generativelanguage.googleapis.com/ws/'
    'google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent',
  );
}

/// Never filter or drop audio. Only classify the tail *after* a server final
/// to decide whether another final is still expected. One non-quiet frame
/// latches the normal deadline until the next authoritative transcript.
enum _AudioAfterFinal {
  none,
  silence,
  quiet,
  replayed,
  unconfirmed;

  _AudioAfterFinal include(AudioActivity activity) {
    return activity == AudioActivity.silent && this != quiet ? silence : quiet;
  }
}
