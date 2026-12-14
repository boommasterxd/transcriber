import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/catalog/dictation_evidence.dart';
import '../data/catalog/model_name.dart';
import '../data/models/remote_provider.dart';
import '../services/remote/remote_api_client.dart';
import 'connections_controller.dart';
import 'providers.dart';

/// Identifies which provider + stage a model list is for.
typedef RemoteModelsQuery = ({
  RemoteProviderId provider,
  bool forTranscription,
});

const _catalogRetention = Duration(minutes: 15);

/// One compact listing per provider and active credential revision.
final _remoteModelCatalogProvider = FutureProvider.autoDispose
    .family<_CatalogSnapshot?, RemoteProviderId>(
      _loadCatalog,
      retry: (_, _) => null,
    );

FutureOr<_CatalogSnapshot?> _loadCatalog(Ref ref, RemoteProviderId provider) {
  final controller = ref.watch(connectionsControllerProvider.notifier);
  final (connected, revision, _) = ref.watch(
    connectionsControllerProvider.select(
      (connections) => (
        connections[provider] ?? false,
        controller.catalogRevision(provider),
        controller.catalogVerification(provider),
      ),
    ),
  );
  if (!connected) return null;

  final verified = controller.takeVerifiedCatalog(provider, revision);
  if (verified != null) {
    final snapshot = _CatalogSnapshot(verified.catalog, verified.loadedAt);
    if (!snapshot.isStale) return _keepCatalog(ref, provider, snapshot);
  }

  return _fetchCatalog(ref, provider, controller);
}

Future<_CatalogSnapshot?> _fetchCatalog(
  Ref ref,
  RemoteProviderId provider,
  ConnectionsController controller,
) async {
  var disposed = false;
  RemoteProviderClient? pendingClient;
  ref.onDispose(() {
    disposed = true;
    pendingClient?.close();
  });

  final key = await controller.apiKey(provider);
  if (disposed || key.isEmpty) return null;
  final client = ref.read(modelCatalogClientBuilderProvider)(provider, key);
  pendingClient = client;
  try {
    final catalog = await client.loadModelCatalog();
    if (disposed) return null;
    return _keepCatalog(
      ref,
      provider,
      _CatalogSnapshot(catalog, DateTime.now()),
    );
  } finally {
    pendingClient = null;
    client.close();
  }
}

_CatalogSnapshot _keepCatalog(
  Ref ref,
  RemoteProviderId provider,
  _CatalogSnapshot snapshot,
) {
  final link = ref.keepAlive();
  final expiration = Timer(_catalogRetention, link.close);
  ref.onDispose(expiration.cancel);
  unawaited(_publishHints(ref, provider, snapshot.catalog));
  return snapshot;
}

Future<void> _publishHints(
  Ref ref,
  RemoteProviderId provider,
  ProviderModelCatalog catalog,
) async {
  final cache = ref.read(settingsRepositoryProvider).dictationCache;
  try {
    final current = await cache.read(provider);
    if (!ref.mounted) return;
    await cache.catalog(provider, catalog.dictation, current.epoch);
    if (ref.mounted) ref.invalidate(dictationEvidenceProvider(provider));
  } catch (_) {
    // A storage failure must not discard a valid live model list.
  }
}

final dictationEvidenceProvider = FutureProvider.autoDispose
    .family<DictationEvidence, RemoteProviderId>((ref, provider) {
      ref.watch(connectionsControllerProvider);
      return ref
          .watch(settingsRepositoryProvider)
          .dictationCache
          .read(provider);
    });

/// Revalidates on picker entry or explicit refresh, without starting a second
/// load while a shared request is already pending.
bool refreshRemoteModelCatalog(
  ProviderContainer container,
  RemoteProviderId provider, {
  bool force = false,
}) {
  if (!(container.read(connectionsControllerProvider)[provider] ?? false)) {
    return false;
  }
  final query = _remoteModelCatalogProvider(provider);
  if (!container.read(query.exists)) return false;
  final catalog = container.read(query);
  if (catalog.isLoading) return false;
  if (!force && !catalog.hasError && catalog.value?.isStale == false) {
    return false;
  }
  container.invalidate(query, asReload: true);
  return true;
}

/// Projects a preclassified list from the shared listing for one model picker.
final remoteModelsProvider = FutureProvider.autoDispose
    .family<List<RemoteModelInfo>, RemoteModelsQuery>((ref, query) {
      final provider = _remoteModelCatalogProvider(query.provider);
      final catalog = ref.watch(provider);
      if (catalog.isLoading) {
        return ref
            .watch(provider.future)
            .then((snapshot) => _modelsFor(snapshot, query));
      }
      if (catalog.hasError) {
        Error.throwWithStackTrace(catalog.error!, catalog.stackTrace!);
      }
      return _modelsFor(catalog.requireValue, query);
    }, retry: (_, _) => null);

List<RemoteModelInfo> _modelsFor(
  _CatalogSnapshot? snapshot,
  RemoteModelsQuery query,
) =>
    snapshot?.catalog.modelsFor(forTranscription: query.forTranscription) ??
    const [];

class _CatalogSnapshot {
  _CatalogSnapshot(this.catalog, this._loadedAt);

  final ProviderModelCatalog catalog;
  final DateTime _loadedAt;

  bool get isStale {
    final age = DateTime.now().difference(_loadedAt);
    return age.isNegative || age >= modelCatalogFreshness;
  }
}

/// Read a previously loaded catalog without starting a request or retaining it.
String availableModelName(
  Ref ref,
  RemoteProviderId provider,
  String id, {
  required bool transcription,
}) {
  final query = _remoteModelCatalogProvider(provider);
  if (ref.read(query.exists)) {
    final snapshot = ref.read(query).asData?.value;
    final models = snapshot?.catalog.modelsFor(forTranscription: transcription);
    final model = models?.where((entry) => entry.id == id).firstOrNull;
    if (model != null) return model.display;
  }
  return modelName(id);
}
