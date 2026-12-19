import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/services/audio/desktop_microphone.dart';
import 'package:transcriber/services/audio/desktop_wave_capture.dart';
import 'package:transcriber/services/audio/wave_header.dart';
import 'package:transcriber/services/desktop/desktop_host.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'a delayed WAV header preserves the first samples and byte cap',
    () async {
      final directory = await Directory.systemTemp.createTemp('wave-capture-');
      final file = File('${directory.path}/take.wav');
      final stopped = Completer<void>();
      final capture = _captureUntil(stopped);
      addTearDown(() async {
        if (await file.exists()) await file.delete();
        await directory.delete();
      });

      // The device reaches its budget while the output is still opening.
      final header = waveHeader(6, 16000);
      await IOOverrides.runZoned(
        () => capture.start(file.path, header.length + 6),
        createFile: (_) => _DelayedFile(file, stopped.future),
      );
      await capture.stop();
      expect(capture.progress()['limited'], isTrue);
      expect(await file.readAsBytes(), [...header, 1, 0, 2, 0, 3, 0]);
    },
  );
  for (final samples in [
    <int>[],
    [1, 0, 2, 0, 3],
  ]) {
    test(
      'device loss preserves only complete samples (${samples.length} bytes)',
      () async {
        final directory = await Directory.systemTemp.createTemp('wave-loss-');
        addTearDown(() => directory.delete(recursive: true));
        final file = File('${directory.path}/take.wav');
        final stopped = Completer<void>();
        final lost = Completer<void>();
        final capture = _captureUntil(stopped, samples: samples, lost: lost);
        await capture.start(file.path, 1024);
        lost.complete();
        await stopped.future;
        expect(capture.progress()['failed'], isTrue);
        if (samples.isEmpty) {
          await expectLater(
            capture.stop(),
            throwsA(isA<FileSystemException>()),
          );
        } else {
          await capture.stop();
          expect(await file.readAsBytes(), [
            ...waveHeader(4, 16000),
            1,
            0,
            2,
            0,
          ]);
        }
      },
    );
  }
}

DesktopWaveCapture _captureUntil(
  Completer<void> stopped, {
  List<int> samples = const [1, 0, 2, 0, 3, 0, 4, 0],
  Completer<void>? lost,
}) {
  debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(DesktopHost.channel, (call) async {
    final action = (call.arguments as Map)['action'];
    if (action == 'start') return Uint8List.fromList(samples);
    if (action == 'read' && lost != null) {
      await lost.future;
      throw PlatformException(code: 'device-unavailable');
    }
    if (action == 'stop') stopped.complete();
    await stopped.future;
    return Uint8List(0);
  });
  addTearDown(() {
    messenger.setMockMethodCallHandler(DesktopHost.channel, null);
    debugDefaultTargetPlatformOverride = null;
  });
  return DesktopWaveCapture(
    DesktopMicrophone(() => throw StateError('Unexpected recorder')),
  );
}

final class _DelayedFile extends Fake implements File {
  _DelayedFile(this.file, this.ready);

  final File file;
  final Future<void> ready;

  @override
  Future<File> create({bool recursive = false, bool exclusive = false}) async {
    await file.create(recursive: recursive, exclusive: exclusive);
    return this;
  }

  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) async {
    await ready;
    return file.open(mode: mode);
  }
}
