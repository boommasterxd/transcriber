import '../models/remote_provider.dart';

/// Supported BYOK providers, defaults, and official key-management pages.
class RemoteCatalog {
  const RemoteCatalog._();

  static const List<RemoteProvider> providers = [
    RemoteProvider(id: RemoteProviderId.openai, name: 'OpenAI'),
    RemoteProvider(id: RemoteProviderId.google, name: 'Google Gemini'),
  ];

  /// Providers that offer native audio transcription (ASR).
  static const List<RemoteProviderId> asrProviders = RemoteProviderId.values;

  static RemoteProvider provider(RemoteProviderId id) =>
      providers.firstWhere((p) => p.id == id);

  static const geminiHelium = 'gemini-helium';

  static String summaryDefault(RemoteProviderId provider) => switch (provider) {
    RemoteProviderId.openai => 'gpt-6-luna',
    RemoteProviderId.google => geminiHelium,
  };

  static String editorDefault(RemoteProviderId provider) => switch (provider) {
    RemoteProviderId.openai => 'gpt-6-luna',
    RemoteProviderId.google => 'gemini-4-hydrogen',
  };

  /// Frozen mapping for old approvals that stored no provider ID.
  static const legacyCleanupModels = {
    RemoteProviderId.openai: 'gpt-5.6-luna',
    RemoteProviderId.google: 'gemini-3.8-flash',
  };

  /// Default transcription model id per ASR-capable provider.
  static const Map<RemoteProviderId, String> defaultAsrModelId = {
    RemoteProviderId.openai: 'gpt-transcribe',
    RemoteProviderId.google: 'gemini-transcribe-1',
  };

  static String asrDefault(RemoteProviderId id) =>
      defaultAsrModelId[id] ?? defaultAsrModelId[RemoteProviderId.google]!;

  /// Page where the user creates an API key for each provider.
  static const Map<RemoteProviderId, String> keyUrl = {
    RemoteProviderId.openai: 'https://platform.openai.com/api-keys',
    RemoteProviderId.google: 'https://aistudio.google.com/app/apikey',
  };

  static String keyUrlFor(RemoteProviderId id) =>
      keyUrl[id] ?? keyUrl[RemoteProviderId.google]!;
}
