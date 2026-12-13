import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:transcriber/app_bootstrap.dart';
import 'package:transcriber/data/models/app_settings.dart';
import 'package:transcriber/services/storage/audio_cache_manager.dart';
import 'package:transcriber/services/storage/storage_paths.dart';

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
}

AppBootstrapData _readyData() {
  final database = testDatabase();
  addTearDown(database.close);
  final unused = Directory('unused');
  return AppBootstrapData(
    database: database,
    settings: AppSettings.initial(),
    connections: const {},
    notes: const [],
    cacheManager: AudioCacheManager(
      paths: Future.value(StoragePaths(supportRoot: unused, cacheRoot: unused)),
    ),
  );
}
