import '../../data/catalog/model_name.dart';

/// A model exposed by a provider's model catalog.
class RemoteModelInfo {
  const RemoteModelInfo({required this.id, this.label});

  final String id;
  final String? label;

  String get display => modelName(id, label: label);

  /// Distinct snapshots can share a provider label. Keep the picker unambiguous.
  static List<RemoteModelInfo> distinguish(List<RemoteModelInfo> models) {
    final seen = <String>{};
    final repeated = <String>{};
    for (final model in models) {
      final name = model.display;
      if (!seen.add(name)) repeated.add(name);
    }
    if (repeated.isEmpty) return models;
    return [
      for (final model in models)
        if (repeated.contains(model.display))
          RemoteModelInfo(id: model.id)
        else
          model,
    ];
  }
}
