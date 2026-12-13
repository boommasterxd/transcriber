import '../../data/models/remote_provider.dart';
import 'google_client.dart';
import 'openai_client.dart';
import 'remote_api_client.dart';

typedef ProviderClientBuilder = RemoteProviderClient Function(
  RemoteProviderId provider,
  String apiKey,
);

/// Creates the right provider client for a provider and BYOK key.
class RemoteClientFactory {
  const RemoteClientFactory._();

  static RemoteProviderClient create(RemoteProviderId provider, String apiKey) {
    switch (provider) {
      case RemoteProviderId.openai:
        return OpenAiClient(apiKey: apiKey);
      case RemoteProviderId.google:
        return GoogleClient(apiKey: apiKey);
    }
  }
}

/// One processing run owns its transports. Neither rotated credentials nor
/// another invocation can inherit an authenticated connection from this run.
final class RemoteClientScope {
  RemoteClientScope(this._create);

  final ProviderClientBuilder _create;
  final _clients = <(RemoteProviderId, String), RemoteProviderClient>{};

  RemoteProviderClient open(RemoteProviderId provider, String key) =>
      _clients.putIfAbsent((provider, key), () => _create(provider, key));

  void close() {
    for (final client in _clients.values) {
      client.close();
    }
    _clients.clear();
  }
}
