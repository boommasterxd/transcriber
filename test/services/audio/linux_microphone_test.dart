import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/services/audio/linux_microphone.dart';
import 'package:transcriber/services/desktop/desktop_host.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  test('pause drops late PCM and opens a fresh source on resume', () async {
    final actions = <String>[];
    final pending = [Completer<Uint8List>(), Completer<Uint8List>()];
    final reading = [Completer<void>(), Completer<void>()];
    final stopping = [Completer<void>(), Completer<void>()];
    var segment = -1;
    var first = false;
    messenger.setMockMethodCallHandler(DesktopHost.channel, (call) async {
      expect(call.method, 'microphone');
      final args = call.arguments as Map;
      final action = args['action'] as String;
      actions.add(action);
      if (action == 'start') {
        expect(args['rate'], 24000);
        segment++;
        first = true;
        // The first segment is ready at start. The next one must fall back
        // to reading without replaying the old segment after the pause.
        return segment == 0 ? Uint8List.fromList([7, 0]) : Uint8List(0);
      }
      if (action == 'stop') {
        stopping[segment].complete();
        return null;
      }
      if (first) {
        first = false;
        return Uint8List.fromList([segment + 1, 0]);
      }
      reading[segment].complete();
      return pending[segment].future;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(DesktopHost.channel, null),
    );

    final mic = LinuxMicrophone(24000);
    final recorded = (await mic.start()).expand((pcm) => pcm).toList();
    await reading.first.future;
    final paused = mic.pause();
    await stopping.first.future;
    pending.first.complete(Uint8List.fromList([9, 0]));
    await paused;
    expect(actions.last, 'stop');
    await mic.resume();
    await reading.last.future;
    final stopped = mic.stop();
    await stopping.last.future;
    pending.last.complete(Uint8List.fromList([8, 0]));
    await stopped;

    expect(await recorded, [7, 0, 1, 0, 2, 0]);
    expect(actions, [..._segment, ..._segment]);
  });
}

const _segment = ['start', 'read', 'read', 'stop'];
