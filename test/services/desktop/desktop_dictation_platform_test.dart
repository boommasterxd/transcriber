import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/services/desktop/desktop_dictation_platform.dart';
import 'package:transcriber/services/desktop/desktop_host.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late DesktopDictationPlatform take;
  final writes = <Object?>[];
  final prepared = <Object?>[];
  var result = 'inserted';

  setUp(() {
    writes.clear();
    prepared.clear();
    result = 'inserted';
    take = DesktopDictationPlatform('first', clipboard: false);
    messenger.setMockMethodCallHandler(DesktopHost.channel, (call) async {
      if (call.method == 'end') return null;
      if (call.method == 'prepare') {
        prepared.add(call.arguments);
        return 'atStop';
      }
      expect(call.method, 'commit');
      writes.add(call.arguments);
      return result;
    });
  });
  tearDown(() async {
    messenger.setMockMethodCallHandler(DesktopHost.channel, null);
    await take.close();
  });

  test(
    'corrections stay in the pill and only one final insert is sent',
    () async {
      expect(await take.setComposingText('first', 'one'), isTrue);
      expect(await take.commitText('first', 'one'), isFalse);
      expect(await take.setComposingText('first', 'two'), isTrue);
      expect(await take.clearComposingText('other'), isFalse);
      expect(take.preview, 'two');
      expect(writes, isEmpty);

      take.prepareInsertion(automatic: false);
      take.prepareInsertion(automatic: true);
      expect(prepared, ['first']);
      expect(await take.commitText('other', 'stale'), isFalse);
      expect(await take.commitText('first', 'two\u0000three'), isFalse);
      final deliveries = await Future.wait([
        take.commitText('first', 'two'),
        take.commitText('first', 'two'),
      ]);
      expect(deliveries, [true, false]);
      expect(take.preview, isEmpty);
      expect(writes.single, {
        'id': 'atStop',
        'text': 'two',
        'clipboard': false,
      });
      expect(take.takePendingText(), isNull);
    },
  );

  test('revocation invalidates a pending start and all late edits', () {
    return _checkActivation(take, messenger);
  });

  test('a time limit cannot retarget another app after focus loss', () async {
    result = 'notSent';
    take.prepareInsertion(automatic: true);
    expect(await take.commitText('first', 'final'), isTrue);
    expect(prepared, isEmpty);
    expect(writes.single, {'id': 'first', 'text': 'final', 'clipboard': false});
    expect(take.takePendingText(), 'final');
    expect(take.takePendingText(), isNull);
  });

  test('an uncertain send never leaves a second insert available', () async {
    result = 'uncertain';
    take.prepareInsertion(automatic: false);
    expect(await take.commitText('first', 'final'), isFalse);
    expect(take.takePendingText(), isNull);
    expect(await take.commitText('first', 'final'), isFalse);
    expect(writes, hasLength(1));
  });
}

Future<void> _checkActivation(
  DesktopDictationPlatform take,
  TestDefaultBinaryMessenger messenger,
) async {
  final validating = Completer<void>();
  final checked = Completer<bool>();
  messenger.setMockMethodCallHandler(DesktopHost.channel, (call) {
    if (call.method == 'end') return Future.value();
    expect(call.method, 'validate');
    expect(call.arguments, 'first');
    validating.complete();
    return checked.future;
  });
  final opening = take.activate();
  await validating.future;
  await expectLater(
    take.startRecording('first', 16000),
    throwsA(
      isA<PlatformException>().having((e) => e.code, 'code', 'editor_changed'),
    ),
  );
  take.revoke();
  checked.complete(true);
  expect(await opening, isFalse);
  take.prepareInsertion(automatic: false);
  expect(await take.setComposingText('first', 'late'), isFalse);
  expect(await take.commitText('first', 'late'), isFalse);
  expect((await take.editorState()).supported, isFalse);
  expect(take.preview, isEmpty);
}
