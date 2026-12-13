import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:transcriber/app_bootstrap.dart';
import 'package:transcriber/core/l10n/app_strings.dart';
import 'package:transcriber/data/models/app_settings.dart';
import 'package:transcriber/services/storage/audio_cache_manager.dart';
import 'package:transcriber/services/storage/storage_paths.dart';
import 'package:transcriber/share_entrypoint.dart';

import 'support/app_test_fakes.dart';

void main() {
  testWidgets('ready app accepts input while the startup artwork fades', (
    tester,
  ) async {
    final load = Completer<AppBootstrapData>();
    var taps = 0;

    await runBootstrappedApp(
      app: MaterialApp(
        home: Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => taps++,
              child: const Text('Ready'),
            ),
          ),
        ),
      ),
      loadBootstrap: () => load.future,
    );
    await tester.pump();
    final artwork = find.text('Transcriber');
    final loadingStatus = find.semantics.byLabel('Transcriber, Loading');
    expect(loadingStatus, findsOne);

    load.complete(_readyData());
    await tester.idle();
    await tester.pump();
    expect(artwork, findsOneWidget);
    expect(loadingStatus, findsNothing);
    await tester.tap(find.text('Ready'));
    expect(taps, 1);
    await tester.pumpAndSettle();
    expect(artwork, findsNothing);
  });

  testWidgets('failed startup can retry with animations disabled', (
    tester,
  ) async {
    final dispatcher = tester.platformDispatcher;
    dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    final first = Completer<AppBootstrapData>();
    final retry = Completer<AppBootstrapData>();
    var attempts = 0;
    await runBootstrappedApp(
      app: const MaterialApp(home: Scaffold(body: Text('Ready'))),
      loadBootstrap: () => attempts++ == 0 ? first.future : retry.future,
    );
    final artwork = find.text('Transcriber');
    await tester.pumpAndSettle();
    expect(artwork, findsOneWidget);

    first.completeError(StateError('Startup failed'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(artwork, findsOneWidget);

    retry.complete(_readyData());
    await tester.idle();
    await tester.pump();
    expect(find.text('Ready'), findsOneWidget);
    expect(artwork, findsNothing);
    expect(attempts, 2);
  });

  _testShareEntrypoint();
}

void _testShareEntrypoint() {
  testWidgets('a failed share stays open until the user dismisses it', (
    tester,
  ) async {
    final share = await _pendingShare(tester);
    final strings = AppStrings.of(AppLanguage.en);
    expect(find.text(strings.audioPreparing), findsOneWidget);

    share.path.complete(null);
    await tester.pumpAndSettle();
    expect(find.text(strings.audioUnavailable), findsOneWidget);
    expect(find.text(strings.audioImportFailed), findsOneWidget);
    expect(share.calls, ['getInitialSharedPath']);

    await tester.tap(find.text(strings.actionClose));
    await _settleShareClose(tester);
    expect(share.calls, ['getInitialSharedPath', 'finish']);
  });

  testWidgets('cancel returns to the source even with an import pending', (
    tester,
  ) async {
    final share = await _pendingShare(tester);
    final strings = AppStrings.of(AppLanguage.en);
    await tester.tap(find.byTooltip(strings.cancel));
    await _settleShareClose(tester);
    expect(share.calls, ['getInitialSharedPath', 'finish']);

    share.path.complete(null);
    await tester.pumpAndSettle();
    expect(find.text(strings.audioPreparing), findsNothing);
    expect(find.text(strings.audioUnavailable), findsNothing);
    expect(share.calls, ['getInitialSharedPath', 'finish']);
  });
}

Future<({Completer<String?> path, List<String> calls})> _pendingShare(
  WidgetTester tester,
) async {
  final path = Completer<String?>();
  final calls = <String>[];
  const channel = MethodChannel('app/share');
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, (call) async {
    calls.add(call.method);
    if (call.method == 'getInitialSharedPath') return await path.future;
    return true;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  final dispatcher = tester.platformDispatcher;
  dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
    disableAnimations: true,
  );
  addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
  await tester.runAsync(() async {
    await runShareEntrypoint(loadBootstrap: () async => _readyData());
    await tester.pumpAndSettle();
  });
  return (path: path, calls: calls);
}

Future<void> _settleShareClose(WidgetTester tester) async {
  await tester.pumpAndSettle();
  // Give Drift's stream cleanup an event turn outside the widget test clock.
  await tester.runAsync(() => Future<void>(() {}));
  await tester.pumpAndSettle();
}

AppBootstrapData _readyData() {
  final database = testDatabase();
  addTearDown(database.close);
  final unused = Directory('unused');
  return AppBootstrapData(
    database: database,
    settings: const AppSettings(
      appearance: AppearanceSettings(language: AppLanguage.en),
    ),
    connections: const {},
    notes: const [],
    cacheManager: AudioCacheManager(
      paths: Future.value(StoragePaths(supportRoot: unused, cacheRoot: unused)),
    ),
  );
}
