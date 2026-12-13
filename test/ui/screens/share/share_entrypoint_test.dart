import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:transcriber/app_bootstrap.dart';
import 'package:transcriber/share_entrypoint.dart';
import 'package:transcriber/ui/screens/share/share_overlay_sheet.dart';
import 'package:transcriber/ui/screens/share/widgets/share_preparation.dart';

import '../../../support/app_test_fakes.dart';
import 'share_test_support.dart';

void main() {
  testWidgets('back during import wins over a late native failure', (
    tester,
  ) async {
    final share = await _open(tester);
    await tester.binding.handlePopRoute();
    await tester.pump();
    share.result.complete(null);
    await tester.pump();
    // Release Drift’s subscription on the real event loop.
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(find.byType(ShareSheetContent), findsNothing);
    expect(find.text(shareTestStrings.audioImportFailed), findsNothing);
    expect(share.calls, ['getInitialSharedPath', 'finish']);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

Future<({Completer<String?> result, List<String> calls})> _open(
  WidgetTester tester,
) async {
  await tester.pumpWidget(const SizedBox.shrink());
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  final database = testDatabase();
  addTearDown(database.close);
  const channel = MethodChannel('app/share');
  final messenger = tester.binding.defaultBinaryMessenger;
  final result = Completer<String?>();
  final calls = <String>[];
  messenger.setMockMethodCallHandler(channel, (call) async {
    calls.add(call.method);
    if (call.method == 'getInitialSharedPath') return result.future;
    return true;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  await runShareEntrypoint(
    loadBootstrap: () async => AppBootstrapData(
      database: database,
      settings: shareTestSettings(),
      connections: const {},
      notes: const [],
      cacheManager: testAudioCacheManager(),
    ),
  );
  await tester.pump();
  await tester.pump();
  expect(find.byType(SharePreparation), findsOneWidget);
  expect(calls, ['getInitialSharedPath']);
  return (result: result, calls: calls);
}
