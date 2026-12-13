import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/data/models/speech_preferences.dart';
import 'package:transcriber/services/dictation/google_live_transcription_client.dart';
import 'package:transcriber/services/dictation/live_transcription.dart';

import 'live_test_support.dart';

late LiveClientTestHarness<GoogleLiveTranscriptionClient> harness;
FakeLiveSocket get socket => harness.socket;
GoogleLiveTranscriptionClient get client => harness.client;
List<LiveTranscriptionEvent> get events => harness.events;

void main() {
  setUp(() async {
    harness = LiveClientTestHarness.create(
      (connector) => GoogleLiveTranscriptionClient(
        const LiveTranscriptionConfig(
          provider: RemoteProviderId.google,
          modelId: 'gemini-transcribe-live-1',
          credentials: DictationCredentials('secret-google-key'),
          languageCode: null,
          speech: SpeechPreferences(words: ['BigQuery']),
        ),
        connector: connector.call,
      ),
    );
  });

  tearDown(() => harness.close());

  _registerTranscriptionTests();
}

void _registerTranscriptionTests() {
  test('uses Gemini Transcribe Live 1 for 16 kHz dictation', () async {
    await _connectGoogleClient();

    final setup = jsonDecode(socket.sent.first) as Map<String, dynamic>;
    expect(setup['setup']['model'], 'models/gemini-transcribe-live-1');
    expect(setup['setup']['inputAudioTranscription'], {
      'languageCodes': <String>[],
      'mode': 'VERBATIM',
      'customVocabulary': ['BigQuery'],
    });

    client.addAudio(Uint8List.fromList([4, 5, 6]));
    socket.controller.add(
      jsonEncode({
        'serverContent': {
          'interimInputTranscription': {'text': 'Guten'},
        },
      }),
    );
    socket.controller.add(
      jsonEncode({
        'serverContent': {
          'inputTranscription': {'text': 'Guten Tag'},
        },
      }),
    );
    await pumpEventQueue();

    final audio = jsonDecode(socket.sent[1]) as Map<String, dynamic>;
    expect(audio['realtimeInput']['audio']['mimeType'], 'audio/pcm;rate=16000');
    expect(base64Decode(audio['realtimeInput']['audio']['data'] as String), [
      4,
      5,
      6,
    ]);
    expect(events.whereType<LiveTranscriptionPartial>().single.text, 'Guten');
    expect(events.whereType<LiveTranscriptionFinal>().single.text, 'Guten Tag');
  });

  test('signals stream end and completes when the server finalizes', () async {
    await _connectGoogleClient();

    final finishing = client.finish();
    await pumpEventQueue();
    expect(jsonDecode(socket.sent.last), {
      'realtimeInput': {'audioStreamEnd': true},
    });
    socket.controller.add(
      jsonEncode({
        'serverContent': {'turnComplete': true},
      }),
    );
    await finishing;
  });
}

Future<void> _connectGoogleClient() =>
    connectLiveClient(client, socket, {'setupComplete': {}});
