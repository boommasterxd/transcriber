import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/services/desktop/desktop_dictation_platform.dart';
import 'package:transcriber/services/desktop/desktop_host.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const plugin = MethodChannel('com.llfbandit.record/messages');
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
    try {
      await take.close();
    } finally {
      messenger.setMockMethodCallHandler(plugin, null);
      debugDefaultTargetPlatformOverride = null;
    }
  });

  test(
    'corrections stay in the pill and only one final insert is sent',
    () async {
      final corrected = await _previewCorrection(take);
      expect(writes, isEmpty);

      take.prepareInsertion(automatic: false);
      take.prepareInsertion(automatic: true);
      expect(prepared, ['first']);
      expect(await take.commitText('other', 'stale'), isFalse);
      expect(await take.commitText('first', 'two\u0000three'), isFalse);
      final deliveries = await Future.wait([
        take.commitText('first', corrected),
        take.commitText('first', corrected),
      ]);
      expect(deliveries, [true, false]);
      expect(take.preview, isEmpty);
      expect(writes.single, {
        'id': 'atStop',
        'text': corrected,
        'clipboard': false,
      });
      expect(take.takePendingText(), isNull);
    },
  );

  for (final platform in [TargetPlatform.linux, TargetPlatform.windows]) {
    _unboundTests(platform, plugin);

    test('$platform never captures audio or edits a revoked take', () async {
      debugDefaultTargetPlatformOverride = platform;
      final methods = _watchRecorder(messenger, plugin);
      await _checkActivation(take, messenger);
      final windows = platform == TargetPlatform.windows;
      expect(methods, windows ? ['create', 'hasPermission'] : isEmpty);
    });
  }

  for (final recovery in [false, true]) {
    final title = recovery
        ? 'an interrupted automatic stop needs confirmation before insertion'
        : 'a time limit cannot retarget another app after focus loss';
    test(title, () async {
      result = 'notSent';
      await _checkAutomaticStop(take, writes, recovery: recovery);
      expect(prepared, isEmpty);
    });
  }

  test('an uncertain send never leaves a second insert available', () async {
    result = 'uncertain';
    take.prepareInsertion(automatic: false);
    expect(await take.commitText('first', 'final'), isFalse);
    expect(take.takePendingText(), isNull);
    expect(await take.commitText('first', 'final'), isFalse);
    expect(writes, hasLength(1));
  });
}

Future<void> _checkAutomaticStop(
  DesktopDictationPlatform take,
  List<Object?> writes, {
  required bool recovery,
}) async {
  take.prepareInsertion(automatic: true);
  expect(await take.commitText('first', 'text', recovery: recovery), isTrue);
  expect(writes, [
    if (!recovery) {'id': 'first', 'text': 'text', 'clipboard': false},
  ]);
  expect(take.takePendingText(), (text: 'text', draft: recovery));
  expect(take.takePendingText(), isNull);
}

void _unboundTests(TargetPlatform platform, MethodChannel plugin) {
  for (final scenario in ['eligible', 'missing', 'changed', 'automatic']) {
    test('$platform field selected during dictation: $scenario', () async {
      debugDefaultTargetPlatformOverride = platform;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      _watchRecorder(messenger, plugin);
      final calls = <String>[];
      messenger.setMockMethodCallHandler(DesktopHost.channel, (call) async {
        calls.add(call.method);
        switch (call.method) {
          case 'prepare':
            expect(call.arguments, DesktopDictationPlatform.withoutField);
            return scenario == 'missing' ? '' : 'atStop';
          case 'commit':
            expect(call.arguments, {
              'id': 'atStop',
              'text': 'corrected',
              'clipboard': true,
            });
            return scenario == 'changed' ? 'notSent' : 'inserted';
          case 'end':
            expect(call.arguments, 'atStop');
            return null;
          default:
            fail('Unexpected call: ${call.method}');
        }
      });
      await _checkUnboundTake(
        automatic: scenario == 'automatic',
        delivered: scenario == 'eligible',
      );
      expect(calls, switch (scenario) {
        'automatic' => <String>[],
        'missing' => ['prepare'],
        _ => ['prepare', 'commit', 'end'],
      });
    });
  }
}

Future<void> _checkUnboundTake({
  required bool automatic,
  required bool delivered,
}) async {
  const id = DesktopDictationPlatform.withoutField;
  final take = DesktopDictationPlatform(id, clipboard: true);
  try {
    expect(await take.activate(), isTrue);
    expect(await take.setComposingText(id, 'draft'), isTrue);
    take.prepareInsertion(automatic: automatic);
    take.prepareInsertion(automatic: true);
    expect(await take.commitText(id, 'corrected'), isTrue);
    expect(await take.commitText(id, 'duplicate'), isFalse);
    expect(take.takePendingText()?.text, delivered ? null : 'corrected');
    expect(take.takePendingText(), isNull);
  } finally {
    await take.close();
  }
}

Future<String> _previewCorrection(DesktopDictationPlatform take) async {
  expect(await take.setComposingText('first', 'one'), isTrue);
  expect(await take.commitText('first', 'one'), isFalse);
  final corrected = '${'first line\n' * 50}\n- one\n- two';
  expect(await take.setComposingText('first', corrected), isTrue);
  expect(await take.clearComposingText('other'), isFalse);
  expect(take.preview, endsWith('first line - one - two'));
  expect(take.preview.length, lessThan(corrected.length));
  return corrected;
}

List<String> _watchRecorder(
  TestDefaultBinaryMessenger messenger,
  MethodChannel plugin,
) {
  final methods = <String>[];
  messenger.setMockMethodCallHandler(plugin, (call) async {
    methods.add(call.method);
    if (call.method != 'hasPermission') return null;
    expect((call.arguments as Map)['request'], isFalse);
    return true;
  });
  return methods;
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
