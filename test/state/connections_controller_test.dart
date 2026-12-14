import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/data/database/app_database.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/services/remote/openai_client.dart';
import 'package:transcriber/state/connections_controller.dart';
import 'package:transcriber/state/providers.dart';
import 'package:transcriber/state/remote_models_provider.dart';

import '../services/remote/http_test_client.dart';
import 'state_test_fakes.dart';

void main() {
  final fixture = _ConnectionsFixture();
  setUp(fixture.setUp);
  tearDown(fixture.tearDown);
  _registerCatalogTests(fixture);

  test('does not replace a stored key when validation fails', () async {
    fixture.repository.keys[RemoteProviderId.openai] = 'stable-key';
    fixture.tester.error = StateError('invalid credentials');

    await expectLater(
      fixture.controller.connect(RemoteProviderId.openai, 'replacement'),
      throwsStateError,
    );

    expect(fixture.repository.keys[RemoteProviderId.openai], 'stable-key');
    expect(fixture.connections[RemoteProviderId.openai], isTrue);
  });

  test('replaces a stored key only after successful validation', () async {
    fixture.repository.keys[RemoteProviderId.openai] = 'old-key';

    await fixture.controller.connect(RemoteProviderId.openai, 'new-key');

    expect(fixture.repository.keys[RemoteProviderId.openai], 'new-key');
    expect(fixture.tester.calls, [(RemoteProviderId.openai, 'new-key')]);
  });

  test('disconnect removes only the selected provider key', () async {
    fixture.repository.keys.addAll({
      RemoteProviderId.openai: 'openai-key',
      RemoteProviderId.google: 'google-key',
    });

    await fixture.controller.disconnect(RemoteProviderId.openai);

    expect(fixture.repository.keys, {RemoteProviderId.google: 'google-key'});
    expect(fixture.controller.isConnected(RemoteProviderId.openai), isFalse);
    expect(fixture.controller.isConnected(RemoteProviderId.google), isFalse);
  });
}

void _registerCatalogTests(_ConnectionsFixture fixture) {
  test('both model lists reuse the listing for the newly stored key', () async {
    const asr = (provider: RemoteProviderId.openai, forTranscription: true);
    const summary = (
      provider: RemoteProviderId.openai,
      forTranscription: false,
    );
    final asrProvider = remoteModelsProvider(asr);
    final summaryProvider = remoteModelsProvider(summary);
    await fixture.controller.connect(asr.provider, 'old-key');
    final asrSubscription = fixture.container.listen(asrProvider, (_, _) {});
    final summarySubscription = fixture.container.listen(
      summaryProvider,
      (_, _) {},
    );
    addTearDown(asrSubscription.close);
    addTearDown(summarySubscription.close);

    // Both choices must use the verified credential's catalog immediately.
    final first = fixture.container.read(asrProvider).requireValue;
    expect(first.map((model) => model.id), ['gpt-4o-transcribe']);
    final second = fixture.container.read(summaryProvider).requireValue;
    expect(second.map((model) => model.id), ['gpt-4o']);
    expect(fixture.tester.calls, [(asr.provider, 'old-key')]);

    await fixture.controller.connect(asr.provider, 'new-key');
    final rotated = fixture.container.read(asrProvider).requireValue;
    expect(rotated.map((model) => model.id), ['gpt-transcribe']);
    expect(fixture.tester.calls, [
      (asr.provider, 'old-key'),
      (asr.provider, 'new-key'),
    ]);
  });
}

final class _ConnectionsFixture {
  late AppDatabase database;
  late FakeSettingsRepository repository;
  late _CredentialTester tester;
  late ProviderContainer container;

  void setUp() {
    database = createTestDatabase();
    repository = FakeSettingsRepository(database);
    tester = _CredentialTester();
    container = ProviderContainer(
      overrides: [
        initialConnectionsProvider.overrideWithValue(const {
          RemoteProviderId.openai: true,
          RemoteProviderId.google: false,
        }),
        settingsRepositoryProvider.overrideWithValue(repository),
        modelCatalogClientBuilderProvider.overrideWithValue(tester.client),
      ],
    );
  }

  ConnectionsController get controller =>
      container.read(connectionsControllerProvider.notifier);
  Map<RemoteProviderId, bool> get connections =>
      container.read(connectionsControllerProvider);

  Future<void> tearDown() async {
    container.dispose();
    await database.close();
  }
}

final class _CredentialTester {
  final List<(RemoteProviderId, String)> calls = [];
  Object? error;

  OpenAiClient client(RemoteProviderId provider, String key) {
    final failure = error;
    if (failure != null) throw failure;
    return OpenAiClient(
      apiKey: key,
      httpClient: RecordingHttpClient((request) async {
        calls.add((provider, key));
        expect(request.url.path, '/v1/models');
        return jsonResponse({
          'data': [
            {'id': key == 'old-key' ? 'gpt-4o-transcribe' : 'gpt-transcribe'},
            {'id': 'gpt-4o'},
          ],
        });
      }),
    );
  }
}
