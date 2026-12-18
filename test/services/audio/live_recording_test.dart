import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/data/models/app_settings.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/data/models/speech_preferences.dart';
import 'package:transcriber/services/audio/live_recording.dart';
import 'package:transcriber/services/audio/wave_header.dart';
import 'package:transcriber/services/dictation/live_transcription.dart';

import '../../state/dictation_test_support.dart';

void main() {
  for (final provider in RemoteProviderId.values) {
    test(
      'live recording preserves the final sample and rate for ${provider.id}',
      () async {
        final settings = AppSettings(
          transcription: TranscriptionSettings(provider: provider),
        );
        const off = SpeechPreferences();
        expect(LiveRecording.supported(settings, off), isFalse);
        final speech = SpeechPreferences.decode(
          off
              .copyWith(
                liveRecordingFor:
                    '${provider.id}/${settings.asrModelId(provider)}',
              )
              .encode(),
        );
        expect(LiveRecording.supported(settings, speech), isTrue);
        final directory = await Directory.systemTemp.createTemp('live-take-');
        final file = File('${directory.path}/take.wav');
        addTearDown(() async {
          await file.delete();
          await directory.delete();
        });
        final pcm = Uint8List(32000);
        for (var i = 0; i < pcm.length; i += 2) {
          pcm[i] = 31;
        }
        await file.writeAsBytes([...waveHeader(pcm.length, 16000), ...pcm]);
        final client = FakeLiveTranscriptionClient()
          ..onFinish = const LiveTranscriptionFinal('Complete');
        addTearDown(client.controller.close);
        final take = LiveRecording(
          file.path,
          settings,
          speech,
          Future.value('synthetic'),
          create: (config) {
            expect(config.smartTranscript, isFalse);
            expect(config.speech.dictation, CleanupMode.off);
            return client;
          },
        );
        final result = await take.finish();
        expect(result.result?.text, 'Complete');
        final expected = provider == RemoteProviderId.google ? 32000 : 48000;
        expect(client.audio.expand((frame) => frame), hasLength(expected));
        expect(client.audio.last.last, 0);
        expect(client.audio.last[client.audio.last.length - 2], 31);
        expect(client.closed, isTrue);
      },
    );
  }
}
