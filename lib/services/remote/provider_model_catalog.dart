import '../../data/catalog/dictation_plan.dart';
import '../../data/models/remote_provider.dart';
import 'dictation_catalog.dart';
import 'gemini_model_catalog.dart';
import 'provider_model_capabilities.dart';
import 'remote_model_info.dart';

/// One provider listing, shared by the locally filtered model pickers.
class ProviderModelCatalog {
  ProviderModelCatalog._(_CatalogModels models)
    : _transcription = _sortedModels(models.transcription),
      _summaries = _sortedModels(models.summaries),
      dictation = Map.unmodifiable({
        for (final id in models.transcription.keys)
          id: ?models.routes.forFile(id),
      });

  final Map<String, DictationHint> dictation;

  factory ProviderModelCatalog.openAi(Iterable<Map> rows) {
    final models = _CatalogModels(RemoteProviderId.openai);
    for (final row in rows) {
      models.routes.add(row);
      final id = row['id'];
      if (id is! String) continue;
      final transcription =
          ProviderModelCapabilities.isOpenAiTranscriptionModel(id);
      final summary = ProviderModelCapabilities.isOpenAiSummaryModel(id);
      if (!transcription && !summary) continue;
      final created = row['created'];
      models.add(
        _CatalogEntry(
          RemoteModelInfo(id: id),
          created is int && created > 0 ? created : 0,
        ),
        transcription: transcription,
        summary: summary,
      );
    }
    return ProviderModelCatalog._(models);
  }

  static Future<ProviderModelCatalog> loadGooglePages(
    Stream<Iterable<Map>> pages,
  ) async {
    final models = _CatalogModels(RemoteProviderId.google);
    await for (final rows in pages) {
      for (final row in rows) {
        models.routes.add(row);
        final transcription = geminiCatalogModel(row, forTranscription: true);
        final summary = geminiCatalogModel(row, forTranscription: false);
        final model = transcription ?? summary;
        if (model == null) continue;
        models.add(
          _CatalogEntry.google(model, row),
          transcription: transcription != null,
          summary: summary != null,
        );
      }
    }
    return ProviderModelCatalog._(models);
  }

  final List<RemoteModelInfo> _transcription;
  final List<RemoteModelInfo> _summaries;

  List<RemoteModelInfo> modelsFor({required bool forTranscription}) =>
      forTranscription ? _transcription : _summaries;

  static List<RemoteModelInfo> _sortedModels(
    Map<String, _CatalogEntry> models,
  ) {
    final sorted = models.values.toList()..sort();
    return List.unmodifiable(
      RemoteModelInfo.distinguish([for (final entry in sorted) entry.model]),
    );
  }
}

/// Sort once per listing and keep provider metadata out of the selected model.
class _CatalogEntry implements Comparable<_CatalogEntry> {
  const _CatalogEntry(this.model, this.rank, [this.minor = 0]);

  final RemoteModelInfo model;
  final int rank;
  final int minor;

  // Gemini aliases can carry the generation in their base model. A bare
  // snapshot such as "001" in the version field is not a generation.
  static final _generation = RegExp(
    r'^(?:models/)?gemini-(?:transcribe-)?(\d{1,6})(?:\.(\d{1,6}))?(?:-|$)',
  );
  static final _version = RegExp(r'^([1-9]\d?)\.(\d{1,6})$');

  factory _CatalogEntry.google(RemoteModelInfo model, Map row) {
    final base = row['baseModelId'];
    final version = row['version'];
    final match =
        _generation.firstMatch(model.id) ??
        (base is String ? _generation.firstMatch(base) : null) ??
        (version is String ? _version.firstMatch(version) : null);
    if (match == null) return _CatalogEntry(model, 0);
    return _CatalogEntry(
      model,
      int.parse(match[1]!),
      int.parse(match[2] ?? '0'),
    );
  }

  @override
  int compareTo(_CatalogEntry other) {
    final primary = other.rank.compareTo(rank);
    if (primary != 0) return primary;
    final secondary = other.minor.compareTo(minor);
    return secondary != 0 ? secondary : model.id.compareTo(other.model.id);
  }
}

class _CatalogModels {
  _CatalogModels(RemoteProviderId provider)
    : routes = DictationCatalog(provider);
  final DictationCatalog routes;
  final transcription = <String, _CatalogEntry>{};
  final summaries = <String, _CatalogEntry>{};

  void add(
    _CatalogEntry entry, {
    required bool transcription,
    required bool summary,
  }) {
    if (transcription) this.transcription[entry.model.id] ??= entry;
    if (summary) summaries[entry.model.id] ??= entry;
  }
}
