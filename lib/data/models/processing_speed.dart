import '../catalog/remote_catalog.dart';
import 'remote_provider.dart';

/// Independently configured model choices.
enum RemoteStage {
  transcription,
  summary,
  cleanup;

  bool get forTranscription => this == transcription;
}

/// A confirmed model belongs to one provider and one processing task.
typedef RemoteModelSelection = ({RemoteProviderId provider, String modelId});

enum ProcessingSpeed { standard, fast, ultrafast }

// Exact, endpoint-specific IDs. Catalogs do not advertise paid service tiers.
// See docs/configuration.md for the provider tables and review policy.
const _ultrafast = {
  'gpt-6.2-astra',
  'gpt-6.2-sol',
  'gpt-6-astra',
  'gpt-6.1-sol',
};
const _openAiFast = {
  'gpt-6.3-astra',
  'gpt-6.2-sol',
  'gpt-6.1-terra',
  'gpt-6-luna',
  'gpt-6-sol',
  'gpt-5.6-sol',
  'gpt-5.6-terra',
  'gpt-5.6-luna',
  'gpt-5.5',
  'gpt-5.4',
  'gpt-5.4-mini',
  'gpt-5.2',
  'gpt-5.1',
  'gpt-4.1',
  'gpt-4.1-mini',
  'gpt-4o',
  'gpt-4o-mini',
};
const _googlePriority = {
  RemoteCatalog.geminiHelium,
  'gemini-4-carbon',
  'gemini-4-argon',
  'gemini-4-neon',
  'gemini-4-hydrogen',
  'gemini-3.8-flash',
  'gemini-3.6-flash',
  'gemini-3.5-flash-lite',
  'gemini-3.1-flash-lite',
  'gemini-3.1-pro-preview',
  'gemini-3-flash-preview',
  'gemini-2.5-flash-lite',
};

ProcessingSpeed maximumSpeed(
  RemoteStage stage,
  RemoteProviderId provider,
  String modelId,
) {
  if (provider == RemoteProviderId.google &&
      _googlePriority.contains(modelId)) {
    return ProcessingSpeed.fast;
  }
  if (provider != RemoteProviderId.openai || stage.forTranscription) {
    return ProcessingSpeed.standard;
  }
  if (_ultrafast.contains(modelId)) return ProcessingSpeed.ultrafast;
  return _openAiFast.contains(modelId)
      ? ProcessingSpeed.fast
      : ProcessingSpeed.standard;
}

bool supportsSpeed(
  RemoteStage stage,
  RemoteProviderId provider,
  String modelId,
  ProcessingSpeed speed,
) {
  if (speed == ProcessingSpeed.fast && provider == RemoteProviderId.openai) {
    return !stage.forTranscription && _openAiFast.contains(modelId);
  }
  return speed.index <= maximumSpeed(stage, provider, modelId).index;
}

typedef _SpeedKey = ({RemoteStage stage, RemoteModelSelection model});

/// Paid choices are bounded by the supported model tables above.
final class ProcessingSpeeds {
  const ProcessingSpeeds() : _choices = const {};
  ProcessingSpeeds._(Map<_SpeedKey, ProcessingSpeed> choices)
    : _choices = Map.unmodifiable(choices);
  final Map<_SpeedKey, ProcessingSpeed> _choices;

  ProcessingSpeed forModel(
    RemoteStage stage,
    RemoteProviderId provider,
    String modelId,
  ) =>
      _choices[(stage: stage, model: (provider: provider, modelId: modelId))] ??
      ProcessingSpeed.standard;

  ProcessingSpeeds select(
    RemoteStage stage,
    RemoteModelSelection model,
    ProcessingSpeed speed,
  ) {
    final key = (stage: stage, model: model);
    final choices = {..._choices}..remove(key);
    if (speed != ProcessingSpeed.standard &&
        supportsSpeed(stage, model.provider, model.modelId, speed)) {
      choices[key] = speed;
    }
    return ProcessingSpeeds._(choices);
  }

  Map<String, Object> encode() => {
    for (final stage in RemoteStage.values)
      if (_choices.keys.any((key) => key.stage == stage))
        stage.name: [
          for (final entry in _choices.entries)
            if (entry.key.stage == stage)
              {
                'provider': entry.key.model.provider.id,
                'model': entry.key.model.modelId,
                'speed': entry.value.name,
              },
        ],
  };

  factory ProcessingSpeeds.decode(Object? raw) {
    var result = const ProcessingSpeeds();
    if (raw is! Map) return result;
    for (final stage in RemoteStage.values) {
      final stored = raw[stage.name];
      // Older versions stored one selection per stage.
      for (final item in stored is List ? stored : [stored]) {
        result = result._restore(stage, item);
      }
    }
    return result;
  }

  ProcessingSpeeds _restore(RemoteStage stage, Object? item) {
    if (item case {
      'model': final String id,
      'provider': final String name,
      'speed': final String mode,
    }) {
      final provider = RemoteProviderId.values
          .where((p) => p.id == name)
          .firstOrNull;
      final speed = ProcessingSpeed.values.asNameMap()[mode];
      if (provider != null && speed != null) {
        return select(stage, (provider: provider, modelId: id), speed);
      }
    }
    return this;
  }
}
