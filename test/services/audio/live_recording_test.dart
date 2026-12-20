import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/data/models/app_settings.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/data/models/speech_preferences.dart';
import 'package:transcriber/services/audio/live_recording.dart';
import 'package:transcriber/services/audio/lossless_wave.dart';
import 'package:transcriber/services/audio/wave_header.dart';
import 'package:transcriber/services/dictation/live_transcription.dart';

import '../../state/dictation_test_support.dart';

void main() {
  test(
    'the live deadline seals just the sent PCM, even during a pause',
    _checkLiveBoundary,
  );

  const google = RemoteProviderId.google;
  const auto = CleanupMode.automatic;
  test(
    'OpenAI preserves all live segments and resamples the final sample',
    () => _record(RemoteProviderId.openai, auto, 'Earlier. Complete'),
  );
  test(
    'Gemini Auto replaces earlier words even when dictation cleanup is off',
    () => _record(google, auto, 'Complete'),
  );
  test(
    'Gemini Off keeps every segment even when dictation uses Auto',
    () => _record(google, CleanupMode.off, 'Earlier. Complete'),
  );
  test(
    'Gemini AI editing respects a spoken deletion of the entire recording',
    () => _record(google, CleanupMode.advanced, null),
  );
}

Future<void> _record(
  RemoteProviderId provider,
  CleanupMode mode,
  String? expectedText,
) async {
  final settings = AppSettings(
    transcription: TranscriptionSettings(provider: provider),
  );
  const off = SpeechPreferences();
  expect(LiveRecording.supported(settings, off), isFalse);
  final speech =
      SpeechPreferences.decode(
        jsonEncode({
          'words': <String>[],
          'liveRecordingFor': '${provider.id}/${settings.asrModelId(provider)}',
        }),
      ).copyWith(
        cleanup: CleanupModes(
          recordings: mode,
          dictation: mode == CleanupMode.off
              ? CleanupMode.automatic
              : CleanupMode.off,
        ),
        format: TranscriptFormat.structured,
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
  final clear = expectedText == null;
  final client = FakeLiveTranscriptionClient()
    ..onFinish = LiveTranscriptionFinal(clear ? '' : 'Complete');
  addTearDown(client.controller.close);
  final take = LiveRecording(
    file.path,
    settings,
    speech,
    Future.value('synthetic'),
    create: (config) {
      expect(
        config.smartTranscript,
        provider == RemoteProviderId.google && mode != CleanupMode.off,
      );
      expect(config.speech.dictation, mode);
      expect(
        config.speech.format,
        mode == CleanupMode.advanced
            ? TranscriptFormat.standard
            : TranscriptFormat.structured,
      );
      return client;
    },
  );
  addTearDown(take.cancel);
  await client.firstAudio.future;
  client.controller.add(const LiveTranscriptionFinal('Earlier.'));
  final result = await take.finish();
  expect(result.noSpeech, clear);
  expect(result.result?.text, expectedText);
  final expected = provider == RemoteProviderId.google ? 32000 : 48000;
  expect(client.audio.expand((frame) => frame), hasLength(expected));
  expect(client.audio.last.last, 0);
  expect(client.audio.last[client.audio.last.length - 2], 31);
  expect(client.closed, isTrue);
}

Future<void> _checkLiveBoundary() async {
  final directory = await Directory.systemTemp.createTemp('live-boundary-');
  final file = File('${directory.path}/take.wav');
  final client = FakeLiveTranscriptionClient()
    ..onFinish = const LiveTranscriptionFinal('First');
  addTearDown(() async {
    await client.controller.close();
    await file.delete();
    await directory.delete();
  });
  final pcm = Uint8List(3200)..last = 29;
  await file.writeAsBytes([...waveHeader(pcm.length, 16000), ...pcm]);
  late void Function() expire;
  final take = runZoned(
    () => LiveRecording(
      file.path,
      const AppSettings(),
      SpeechPreferences.fresh,
      Future.value('synthetic'),
      create: (_) => client,
    ),
    zoneSpecification: ZoneSpecification(
      createTimer: (self, parent, zone, delay, callback) {
        if (delay == LiveTranscriptionLimits.maximumSessionDuration) {
          expire = callback;
        }
        return parent.createTimer(zone, delay, callback);
      },
    ),
  );
  addTearDown(take.cancel);
  await client.firstAudio.future;
  expire();
  final rest = Uint8List(160000)
    ..first = 42
    ..last = 3;
  await file.writeAsBytes([
    ...waveHeader(pcm.length + rest.length, 16000),
    ...pcm,
    ...rest,
  ]);
  final result = await take.finish();
  expect(result.result?.text, 'First');
  expect(result.needsFileRetry, isFalse);
  expect(client.closed, isTrue);
  final tail = result.tail!;
  expect(await tail.openRead(file.path).expand((bytes) => bytes).toList(), [
    ...waveHeader(rest.length, 16000),
    ...rest,
  ]);
  await expectLater(
    tail.openRead('${file.path}-other').first,
    throwsFormatException,
  );
  // Compare to an independent file containing only the unconfirmed samples.
  final encoded = await tail.lossless(file.path);
  expect(encoded, isNotNull);
  await file.writeAsBytes([...waveHeader(rest.length, 16000), ...rest]);
  expect(encoded, await losslessWave(file.path, await file.length()));
  expect(await tail.lossless(file.path), isNull);
  await expectLater(tail.openRead(file.path).first, throwsFormatException);
}
