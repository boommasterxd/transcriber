import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/services/desktop/desktop_host.dart';
import 'package:transcriber/services/desktop/paste_grant.dart';
import 'package:transcriber/state/wayland_paste_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'pill stores a rotating grant without reopening a session on startup',
    () async {
      if (!Platform.isLinux) return;
      const storage = FlutterSecureStorage();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final requests = <Object?>[];
      messenger.setMockMethodCallHandler(DesktopHost.channel, (call) async {
        requests.add(call.arguments);
        return switch (call.arguments) {
          {'pill': true} => 'first',
          'second' => true,
          _ => false,
        };
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(DesktopHost.channel, null),
      );
      final first = ProviderContainer();
      expect(await first.read(waylandPasteProvider.future), PasteAccess.off);
      final access = first.read(waylandPasteProvider.notifier);
      expect(await access.change(true, fromPill: true), isTrue);
      await access.renewed('second');
      first.dispose();
      final restart = ProviderContainer();
      addTearDown(restart.dispose);
      expect(
        await restart.read(waylandPasteProvider.future),
        PasteAccess.remembered,
      );
      expect(requests, [
        null,
        {'pill': true},
        null,
        'second',
      ]);
      await restart.read(waylandPasteProvider.notifier).change(false);
      expect(await storage.read(key: pasteGrantKey), isNull);
    },
  );

  test('a revoked paste grant cannot be restored by a late response', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final requests = <Object?>[];
    final started = Completer<void>();
    final reply = Completer<bool>();
    messenger.setMockMethodCallHandler(DesktopHost.channel, (call) async {
      expect(call.method, 'pasteAccess');
      requests.add(call.arguments);
      if (call.arguments == null) return false;
      started.complete();
      return reply.future;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(DesktopHost.channel, null);
    });
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final access = await container.read(waylandPasteProvider.future);
    final controller = container.read(waylandPasteProvider.notifier);
    if (!Platform.isLinux) {
      expect(access, PasteAccess.unsupported);
      expect(await controller.change(true), isFalse);
      expect(requests, isEmpty);
      return;
    }
    expect(access, PasteAccess.off);
    expect(requests, [null]);

    final grant = controller.change(true);
    await started.future;
    expect(await controller.change(true), isFalse);
    controller.closed();
    reply.complete(true);

    expect(await grant, isFalse);
    expect(container.read(waylandPasteProvider).value, PasteAccess.off);
    expect(requests, [null, true]);
  });
}
