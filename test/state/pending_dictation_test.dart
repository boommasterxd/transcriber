import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/services/desktop/desktop_host.dart';
import 'package:transcriber/services/desktop/desktop_insertion.dart';
import 'package:transcriber/state/pending_dictation.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final writes = <Object?>[];
  late Completer<String> target;
  late String commitReply;

  PendingDictation createDraft() {
    writes.clear();
    target = Completer<String>();
    commitReply = 'inserted';
    messenger.setMockMethodCallHandler(DesktopHost.channel, (call) async {
      if (call.method == 'end') return null;
      if (call.method == 'prepare') {
        expect(call.arguments, '');
        return target.future;
      }
      expect(call.method, 'commit');
      writes.add(call.arguments);
      return commitReply;
    });
    late PendingDictation pending;
    pending = PendingDictation('final', () {}, () => pending.dispose());
    addTearDown(() {
      pending.dispose();
      messenger.setMockMethodCallHandler(DesktopHost.channel, null);
    });
    return pending;
  }

  test('only an explicit confirmation can deliver an unsent result', () async {
    final pending = createDraft();
    target.complete('');
    expect(await pending.confirm(clipboard: true), InsertionResult.notSent);
    expect(writes, isEmpty);
    target = Completer<String>();
    final first = pending.confirm(clipboard: false);
    expect(await pending.confirm(clipboard: true), isNull);
    target.complete('current');
    expect(await first, InsertionResult.inserted);
    expect(await pending.confirm(clipboard: true), isNull);
    expect(writes.single, {
      'id': 'current',
      'text': 'final',
      'clipboard': false,
    });
  });

  test('discard during an asynchronous field check revokes it', () async {
    final pending = createDraft();
    final confirming = pending.confirm(clipboard: true);
    pending.dispose();
    target.complete('late');
    expect(await confirming, isNull);
    expect(writes, isEmpty);
  });

  test('only confirmed clipboard refusals keep the draft available', () async {
    final pending = createDraft();
    const refusals = ['pasteInspect', 'pasteRich'];
    for (final reason in refusals) {
      commitReply = reason;
      target.complete('field');
      expect(await pending.confirm(clipboard: true), InsertionResult.notSent);
      expect(pending.notice, reason);
      target = Completer<String>();
    }
    expect(writes, hasLength(refusals.length));
    commitReply = 'unknown';
    target.complete('field');
    expect(await pending.confirm(clipboard: true), InsertionResult.uncertain);
    expect(pending.notice, isNull);
    expect(await pending.confirm(clipboard: true), isNull);
    expect(writes, hasLength(refusals.length + 1));
  });

  testWidgets('a stale draft cannot be sent after expiry', (tester) async {
    final pending = createDraft();
    await tester.pump(const Duration(minutes: 4, seconds: 59));
    expect(pending.remaining, 1);
    final confirming = pending.confirm(clipboard: true);
    await tester.pump(const Duration(seconds: 1));
    target.complete('unrelated');
    expect(await confirming, isNull);
    expect(await pending.confirm(clipboard: true), isNull);
    expect(writes, isEmpty);
  });
}
