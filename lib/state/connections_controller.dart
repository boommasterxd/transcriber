import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/remote_provider.dart';
import '../services/remote/provider_model_catalog.dart';
import 'providers.dart';

const modelCatalogFreshness = Duration(minutes: 5);

typedef VerifiedModelCatalog = ({
  ProviderModelCatalog catalog,
  DateTime loadedAt,
});

/// Tracks which cloud providers have an API key stored (connected), and manages
/// connect / disconnect. Keys live in secure storage via [SettingsRepository].
class ConnectionsController extends Notifier<Map<RemoteProviderId, bool>> {
  final _catalogRevisions = <RemoteProviderId, int>{};
  final _verifiedCatalogs = <RemoteProviderId, _CatalogSeed>{};
  Future<void> _pendingWrite = Future.value();

  bool _resetting = false;
  Future<void> prepareForReset() {
    _resetting = true;
    return _pendingWrite;
  }

  /// Changes only after a stored credential is replaced or removed.
  int catalogRevision(RemoteProviderId provider) =>
      _catalogRevisions[provider] ?? 0;

  /// Changes when a successful key check supplies a replacement catalog.
  Object? catalogVerification(RemoteProviderId provider) =>
      _verifiedCatalogs[provider];

  VerifiedModelCatalog? takeVerifiedCatalog(
    RemoteProviderId provider,
    int revision,
  ) => _verifiedCatalogs[provider]?.take(revision);

  @override
  Map<RemoteProviderId, bool> build() {
    ref.onDispose(() {
      for (final seed in _verifiedCatalogs.values) {
        seed.clear();
      }
      _verifiedCatalogs.clear();
    });
    return Map.of(ref.watch(initialConnectionsProvider));
  }

  bool isConnected(RemoteProviderId provider) => state[provider] ?? false;

  Future<void> connect(RemoteProviderId provider, String key) async {
    final trimmed = key.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('API key must not be empty');
    }
    final verified = await _verify(provider, trimmed);
    if (!ref.mounted) return;
    await _writeCredential(provider, key: trimmed, verified: verified);
  }

  Future<void> test(RemoteProviderId provider) async {
    final revision = catalogRevision(provider);
    final key = await apiKey(provider);
    if (!ref.mounted || revision != catalogRevision(provider)) return;
    if (key.isEmpty) {
      throw StateError('No API key is stored for this provider');
    }
    final verified = await _verify(provider, key);
    if (verified == null ||
        !ref.mounted ||
        revision != catalogRevision(provider)) {
      return;
    }
    _publishCatalog(provider, verified);
    state = {...state};
  }

  Future<void> disconnect(RemoteProviderId provider) =>
      _writeCredential(provider, key: null);

  Future<VerifiedModelCatalog?> _verify(
    RemoteProviderId provider,
    String key,
  ) async {
    final catalog = await ref.read(providerCredentialTesterProvider)(
      provider,
      key,
    );
    return catalog == null
        ? null
        : (catalog: catalog, loadedAt: DateTime.now());
  }

  Future<void> _writeCredential(
    RemoteProviderId provider, {
    required String? key,
    VerifiedModelCatalog? verified,
  }) {
    final write = _pendingWrite.then((_) async {
      if (!ref.mounted || _resetting) return;
      final repository = ref.read(settingsRepositoryProvider);
      if (key == null) {
        await repository.deleteApiKey(provider);
      } else {
        await repository.setApiKey(provider, key);
      }
      if (!ref.mounted) return;
      _catalogRevisions[provider] = catalogRevision(provider) + 1;
      _publishCatalog(provider, verified);
      state = {...state, provider: key != null};
    });
    _pendingWrite = write.then<void>((_) {}, onError: (Object _) {});
    return write;
  }

  void _publishCatalog(
    RemoteProviderId provider,
    VerifiedModelCatalog? verified,
  ) {
    _verifiedCatalogs.remove(provider)?.clear();
    if (verified != null) {
      _verifiedCatalogs[provider] = _CatalogSeed(
        catalogRevision(provider),
        verified,
      );
    }
  }

  Future<String> apiKey(RemoteProviderId provider) async =>
      await ref.read(settingsRepositoryProvider).apiKey(provider) ?? '';
}

final class _CatalogSeed {
  _CatalogSeed(this._revision, this._verified) {
    _expiration = Timer(modelCatalogFreshness, clear);
  }

  final int _revision;
  VerifiedModelCatalog? _verified;
  late final Timer _expiration;

  VerifiedModelCatalog? take(int revision) {
    if (revision != _revision) return null;
    final result = _verified;
    clear();
    return result;
  }

  void clear() {
    _expiration.cancel();
    _verified = null;
  }
}

final connectionsControllerProvider =
    NotifierProvider<ConnectionsController, Map<RemoteProviderId, bool>>(
      ConnectionsController.new,
    );
