import 'dart:async';
import 'dart:convert';

import 'package:transcriber/data/catalog/dictation_mode.dart';
import 'package:transcriber/data/catalog/remote_catalog.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/services/dictation/live_socket.dart';

import 'offline_provider_http.dart';

LiveSocketConnector offlineProviderSocket(RemoteProviderId provider) =>
    (uri, headers, onCancellation) async {
      final model = DictationMode.modelFor(
        provider,
        RemoteCatalog.asrDefault(provider),
      );
      final socket = switch ((provider, uri.toString())) {
        (
          RemoteProviderId.openai,
          'wss://api.openai.com/v1/realtime?intent=transcription',
        )
            when headers['Authorization'] == 'Bearer $offlineProviderKey' =>
          _OpenAiSocket(model),
        (
          RemoteProviderId.google,
          'wss://generativelanguage.googleapis.com/ws/'
              'google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent',
        )
            when headers['x-goog-api-key'] == offlineProviderKey =>
          _GeminiSocket(model),
        _ => throw StateError('Unexpected offline fixture socket.'),
      };
      onCancellation(() => unawaited(socket.close()));
      return socket;
    };

abstract class _FixtureSocket implements LiveSocket {
  _FixtureSocket(this.model);

  final String model;
  final _messages = StreamController<Object?>.broadcast();
  bool ready = false;
  int frames = 0;

  @override
  Stream<Object?> get messages => _messages.stream;

  @override
  int? get closeCode => null;

  @override
  String? get closeReason => null;

  @override
  Future<void> close() => _messages.close();

  @override
  Future<void> send(String message) async {
    if (_messages.isClosed) throw StateError('Fixture socket is closed.');
    if (jsonDecode(message) case final Map<String, dynamic> frame) {
      if (handle(frame)) return;
    }
    throw StateError('Unexpected offline fixture frame.');
  }

  bool handle(Map<String, dynamic> frame);

  void emit(Map<String, Object> frame) => _messages.add(jsonEncode(frame));
}

final class _OpenAiSocket extends _FixtureSocket {
  _OpenAiSocket(super.model);

  int _turn = 1;

  String get _item => 'offline-$_turn';

  @override
  bool handle(Map<String, dynamic> frame) {
    switch (frame) {
      case {
            'type': 'session.update',
            'session': {
              'audio': {
                'input': {'transcription': {'model': final String requested}},
              },
            },
          }
          when !ready && requested == model:
        ready = true;
        emit({
          'type': 'session.updated',
          'session': {
            'type': 'transcription',
            'audio': {
              'input': {
                'transcription': {'model': model},
              },
            },
          },
        });
      case {'type': 'input_audio_buffer.append', 'audio': final String audio}
          when ready && audio.isNotEmpty:
        frames++;
        if (frames == 1) _delta('OpenAI fixture. The notebook is');
        if (frames == 12) _delta(' red');
      case {'type': 'input_audio_buffer.commit'} when ready && frames > 0:
        emit({'type': 'input_audio_buffer.committed', 'item_id': _item});
        emit({
          'type': 'conversation.item.input_audio_transcription.completed',
          'item_id': _item,
          'transcript': 'OpenAI fixture. The notebook is green.',
        });
        _turn++;
        frames = 0;
      default:
        return false;
    }
    return true;
  }

  void _delta(String text) => emit({
    'type': 'conversation.item.input_audio_transcription.delta',
    'item_id': _item,
    'delta': text,
  });
}

final class _GeminiSocket extends _FixtureSocket {
  _GeminiSocket(super.model);

  @override
  bool handle(Map<String, dynamic> frame) {
    switch (frame) {
      case {'setup': {'model': final String requested}}
          when !ready && requested == 'models/$model':
        ready = true;
        emit({'setupComplete': const <String, Object>{}});
      case {'realtimeInput': {'audio': {'data': final String audio}}}
          when ready && audio.isNotEmpty:
        frames++;
        if (frames == 1) _draft('Gemini fixture. The notebook is');
        if (frames == 12) _draft('Gemini fixture. The notebook is red.');
      case {'realtimeInput': {'audioStreamEnd': true}} when ready:
        emit({
          'serverContent': {
            'inputTranscription': {
              'text': frames == 0
                  ? ''
                  : 'Gemini fixture. The notebook is green.',
            },
            'turnComplete': true,
          },
        });
      default:
        return false;
    }
    return true;
  }

  void _draft(String text) => emit({
    'serverContent': {
      'interimInputTranscription': {'text': text},
    },
  });
}
