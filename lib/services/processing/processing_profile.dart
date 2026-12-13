import '../../data/catalog/model_name.dart';
import '../../data/catalog/remote_catalog.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/remote_provider.dart';

/// Resolved display information for one cloud processing stage.
final class StageInfo {
  const StageInfo({required this.name, required this.provider});

  final String name;
  final RemoteProviderId provider;

  String get displayName => modelName(name);
  String get providerName => RemoteCatalog.provider(provider).name;
}

/// Provider and model labels for the independently configured cloud stages.
final class ProcessingProfile {
  const ProcessingProfile({required this.asr, required this.summary});

  final StageInfo asr;
  final StageInfo summary;

  String get combinedLabel => '${asr.displayName} · ${summary.displayName}';

  factory ProcessingProfile.resolve(AppSettings settings) => ProcessingProfile(
    asr: StageInfo(
      name: settings.asrModelId(settings.asrProvider),
      provider: settings.asrProvider,
    ),
    summary: StageInfo(
      name: settings.summaryModelId(settings.summaryProvider),
      provider: settings.summaryProvider,
    ),
  );
}
