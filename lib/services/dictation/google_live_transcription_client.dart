import 'dart:convert';
import 'dart:typed_data';

import '../../data/catalog/dictation_plan.dart';
import 'live_failure_classifier.dart';
import 'live_socket.dart';
import 'live_transcription.dart';
import 'setup_rejection.dart';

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
  String _previous = '';
  String _draft = '';
  bool _sentAudio = false;
  bool _finishing = false;

  @override
  Future<void> connect() => connectWithSetup(liveUri, {
    'x-goog-api-key': _config.apiKey,
  }, _setupMessage());

  @override
  void addAudio(Uint8List pcm) {
    if (activeSocket == null || pcm.isEmpty || isClosed) return;
    _sentAudio = true;
    send({
      'realtimeInput': {
        'audio': {
          'data': base64Encode(pcm),
          'mimeType': 'audio/pcm;rate=${_config.sampleRate}',
        },
      },
    });
  }

  @override
  Future<void> finish() {
    _finishing = true;
    return sendAndAwaitFinal({
      'realtimeInput': {'audioStreamEnd': true},
    });
  }

  Map<String, Object> _setupMessage() {
    final languageCodes = <String>[];
    if (_config.languageCode case final language?) languageCodes.add(language);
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
    if (!_emitTranscript(content, 'interimInputTranscription', partial: true)) {
      return;
    }
    if (!_emitTranscript(content, 'inputTranscription', partial: false)) {
      return;
    }
    if (content.containsKey('turnComplete') &&
        content['turnComplete'] is! bool) {
      rejectMalformedResponse();
      return;
    }
    if (content['turnComplete'] == true) {
      completeFinalization();
    }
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
    _observe(text, partial);
    emit(
      partial ? LiveTranscriptionPartial(text) : LiveTranscriptionFinal(text),
    );
    if (!partial) completeFinalization();
    return true;
  }

  void _observe(String text, bool partial) {
    final record = _config.observed;
    if (record == null) return;
    if (partial) {
      _draft = text;
      record(DictationFeature.partial);
      if (!_finishing) record(DictationFeature.continuous);
      return;
    }
    record(DictationFeature.finalText);
    final revised = !text.startsWith(_previous);
    final suffix = revised ? '' : text.substring(_previous.length).trimLeft();
    if (_config.smartTranscript && (revised || !suffix.startsWith(_draft))) {
      record(DictationFeature.correction);
    }
    _draft = '';
    _previous = text;
  }

  static final Uri liveUri = Uri.parse(
    'wss://generativelanguage.googleapis.com/ws/'
    'google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent',
  );
}
