import '../../data/catalog/dictation_plan.dart';
import '../../data/models/remote_provider.dart';
import 'provider_model_capabilities.dart';

/// Correlate endpoints across all pages before filtering out live-only models.
/// The provider never receives an ID manufactured from a naming convention.
final class DictationCatalog {
  DictationCatalog(this.provider);
  final RemoteProviderId provider;
  final _entries = <String, _Listing>{};
  final _byFamily = <String, Set<String>>{};
  static final _live = RegExp(r'(^|[-_.])(live|realtime)(?=[-_.]|$)');
  static final _task = RegExp(
    r'(^|[-_.])(transcribe|transcription|whisper|asr)([-_.]|$)',
  );
  static final _safe = RegExp(r'^[a-z0-9]+(?:[._-][a-z0-9]+)*$');

  void add(Map raw) {
    final entry = _parse(raw);
    if (entry == null) return;
    _entries[entry.id] = entry;
    if (entry.methodsKnown && !entry.bidi) return;
    if (!_live.hasMatch(entry.id) && !entry.bidi) return;
    if (!_task.hasMatch(entry.id) && !_task.hasMatch(entry.base ?? '')) return;
    for (final name in [entry.id, ?entry.base]) {
      final family = name.replaceAll(_live, '');
      (_byFamily[family] ??= {}).add(entry.id);
    }
  }

  _Listing? _parse(Map raw) {
    final google = provider == RemoteProviderId.google;
    final id = _identifier(raw[google ? 'name' : 'id']);
    if (id == null) return null;
    final methods = google ? raw['supportedGenerationMethods'] : null;
    if (methods != null &&
        (methods is! List || methods.any((m) => m is! String))) {
      return null;
    }
    final bidi = methods is List && methods.contains('bidiGenerateContent');
    final base = google ? _identifier(raw['baseModelId']) : null;
    final version = google ? raw['version'] : raw['created'];
    final revision = version is int ? version.toString() : _identifier(version);
    return _Listing(
      id,
      base,
      revision,
      bidi,
      methods is List && methods.isNotEmpty,
    );
  }

  DictationHint? forFile(String id) {
    final entry = _entries[id];
    if (entry == null) return null;
    final partner = _partner(entry);
    final google = provider == RemoteProviderId.google;
    final direct =
        google &&
        (entry.bidi ||
            (!entry.methodsKnown &&
                ProviderModelCapabilities.usesGeminiNativeTranscription(id)));
    return DictationHint(
      partner: partner?.id,
      revision: [
        entry.base,
        entry.version,
        partner?.version,
      ].map((v) => v ?? '').join('/'),
      direct: direct,
    );
  }

  _Listing? _partner(_Listing file) {
    for (final family in [file.id, ?file.base]) {
      final matches = (_byFamily[family] ?? const <String>{})
          .where((id) => id != file.id)
          .map((id) => _entries[id]!)
          .where((other) => _matches(file, other))
          .take(2)
          .toList();
      if (matches.length > 1) return null;
      if (matches.isNotEmpty) return matches.single;
    }
    return null;
  }

  bool _matches(_Listing file, _Listing other) {
    if (provider == RemoteProviderId.google &&
        file.version != null &&
        other.version != null &&
        file.version != other.version) {
      return false;
    }
    if (other.id.replaceAll(_live, '') == file.id) return true;
    // A base family alone must not silently move a snapshot to another version.
    return file.version != null &&
        other.version == file.version &&
        other.bidi &&
        (file.base ?? file.id) ==
            (other.base ?? other.id).replaceAll(_live, '');
  }

  static String? _identifier(Object? value) {
    if (value is! String || value.length > 207) return null;
    final id = value.startsWith('models/') ? value.substring(7) : value;
    return id.length <= 200 && _safe.firstMatch(id)?.end == id.length
        ? id
        : null;
  }
}

class _Listing {
  const _Listing(
    this.id,
    this.base,
    this.version,
    this.bidi,
    this.methodsKnown,
  );
  final String id;
  final String? base;
  final String? version;
  final bool bidi;
  final bool methodsKnown;
}
