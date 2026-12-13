import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/services/audio/audio_recorder_service.dart';
import 'package:transcriber/services/storage/audio_cache_manager.dart';
import 'package:transcriber/services/storage/storage_paths.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('pausing stops progress calls and drops pending samples', () async {
    const channel = MethodChannel('app/recording');
    const plugin = MethodChannel('com.llfbandit.record/messages');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final firstSample = Completer<Map<String, Object>>();
    const sample = {'bytes': 32000, 'level': 0.5};
    var progressCalls = 0;
    final timers = <_ManualTimer>[];
    messenger.setMockMethodCallHandler(plugin, (_) async => null);
    messenger.setMockMethodCallHandler(channel, (call) async {
      return switch (call.method) {
        'pause' || 'resume' => true,
        'progress' => ++progressCalls == 1 ? await firstSample.future : sample,
        _ => null,
      };
    });
    final recorder = AudioRecorderService(
      cacheManager: AudioCacheManager(
        paths: Future.value(
          StoragePaths(
            supportRoot: Directory('/fixture/support'),
            cacheRoot: Directory('/fixture/cache'),
          ),
        ),
      ),
      recordingDestination: () async => '/fixture/recording.wav',
      periodicTimer: (_, callback) {
        final timer = _ManualTimer(callback);
        timers.add(timer);
        return timer;
      },
    );
    final events = <RecordingProgress>[];
    final subscription = recorder.progressStream.listen(events.add);
    try {
      await recorder.start();
      timers.single.fire();
      expect(progressCalls, 1);

      await recorder.pause();
      expect(timers.single.isActive, isFalse);
      timers.single.fire();
      firstSample.complete(sample);
      await Future<void>(() {});
      expect(progressCalls, 1);
      expect(events, isEmpty);

      await recorder.resume();
      expect(timers, hasLength(2));
      final nextSample = recorder.progressStream.first;
      timers.last.fire();
      expect(
        (await nextSample.timeout(const Duration(seconds: 1))).elapsedSec,
        1,
      );
      expect(progressCalls, 2);
    } finally {
      if (!firstSample.isCompleted) firstSample.complete(sample);
      await subscription.cancel();
      await recorder.dispose();
      messenger.setMockMethodCallHandler(channel, null);
      messenger.setMockMethodCallHandler(plugin, null);
    }
  });
}

final class _ManualTimer implements Timer {
  _ManualTimer(this._callback);

  final void Function(Timer) _callback;

  @override
  bool isActive = true;

  @override
  int tick = 0;

  @override
  void cancel() => isActive = false;

  void fire() {
    if (!isActive) return;
    tick++;
    _callback(this);
  }
}
