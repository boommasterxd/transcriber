import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

import '../catalog/dictation_evidence.dart';
import '../catalog/dictation_plan.dart';
import '../models/remote_provider.dart';
import 'dictation_lease.dart';

/// No audio, words, transcript, credential or credential digest is cached.
final class DictationCache {
  DictationCache(this._storage, {DateTime Function()? clock})
    : _now = clock ?? DateTime.now;

  final FlutterSecureStorage _storage;
  final DateTime Function() _now;
  static const _maxEntries = 48;
  static const _maxHints = 256;
  static const _maxBytes = 192 * 1024;
  static final _safeId = RegExp(r'^[a-z0-9]+(?:[._-][a-z0-9]+)*$');
  static final _safeRevision = RegExp(r'^[a-z0-9._/-]*$');
  static final _writes = <RemoteProviderId, Future<void>>{};

  static Future<void> drain() async {
    await Future.wait(_writes.values.toList());
  }

  static String storageKey(RemoteProviderId provider) =>
      'dictation_v1_${provider.id}';

  Future<DictationEvidence> read(RemoteProviderId provider) async =>
      (await _load(provider)).forUse(provider);

  Future<DictationEvidence> _load(RemoteProviderId provider) async {
    try {
      final raw = await _storage.read(key: storageKey(provider));
      if (raw == null || raw.length > _maxBytes) {
        return const DictationEvidence();
      }
      final json = jsonDecode(raw) as Map;
      final time = _date(json['at']);
      final now = _now();
      final current =
          time != null &&
          DictationEvidence.fresh(now, time, DictationEvidence.catalogLifetime);
      return DictationEvidence(
        epoch: json['epoch'] as String,
        hints: _decodeHints(json['hints'] as Map),
        catalogTime: current ? time : null,
        results: _decodeResults(json['results'] as Map, now),
      );
    } catch (_) {
      // Corrupt or inaccessible optional metadata cannot authorize a route.
      return const DictationEvidence();
    }
  }

  DateTime? _date(Object? value) => value is int
      ? DateTime.fromMillisecondsSinceEpoch(value, isUtc: true)
      : null;

  Map<String, DictationHint> _decodeHints(Map raw) {
    final hints = <String, DictationHint>{};
    for (final item in raw.entries.take(_maxHints)) {
      final id = item.key as String;
      final data = item.value as Map;
      final partner = data['partner'] as String?;
      final revision = data['revision'] as String;
      if (!_validId(id) ||
          (partner != null && !_validId(partner)) ||
          revision.length > 608 ||
          !_safeRevision.hasMatch(revision)) {
        continue;
      }
      hints[id] = DictationHint(
        partner: partner,
        revision: revision,
        direct: data['direct'] == true,
      );
    }
    return Map.unmodifiable(hints);
  }

  bool _validId(String id) =>
      id.length <= 200 && _safeId.firstMatch(id)?.end == id.length;

  Map<String, FeatureMap> _decodeResults(Map raw, DateTime now) {
    final results = <String, FeatureMap>{};
    for (final item in raw.entries.take(_maxEntries)) {
      final key = item.key as String;
      if (key.length > 1100 || DictationPlan.routeOf(key) == null) continue;
      final data = item.value as Map;
      final features = <DictationFeature, FeatureResult>{};
      for (final feature in DictationFeature.values) {
        final value = data[feature.name];
        if (value is! int || value == 0) continue;
        final time = _date(value.abs())!;
        final valid = value > 0
            ? !time.isAfter(now)
            : DictationEvidence.fresh(
                now,
                time,
                DictationEvidence.negativeLifetime,
              );
        if (valid) {
          features[feature] = (
            time: time,
            support: value > 0 ? Support.supported : Support.unsupported,
          );
        }
      }
      if (features.isNotEmpty) results[key] = features;
    }
    return Map.unmodifiable(results);
  }

  Future<void> rotate(
    RemoteProviderId provider,
    Future<void> Function() change, {
    Future<bool> Function()? unchanged,
  }) => _enqueue(provider, () async {
    if (unchanged != null && await unchanged()) return;
    await _save(provider, DictationEvidence(epoch: const Uuid().v4()));
    await change();
  });

  Future<void> catalog(
    RemoteProviderId provider,
    Map<String, DictationHint> hints,
    String epoch, {
    String? selected,
  }) => _enqueue(provider, () async {
    final current = await read(provider);
    if (current.epoch != epoch) return;
    final next = current.withCatalog(provider, hints, _now());
    final priority = <String>{?selected, ...next.observedHints(provider).keys};
    await _save(
      provider,
      DictationEvidence(
        epoch: epoch,
        hints: _boundedHints(hints, priority),
        catalogTime: next.catalogTime,
        results: next.results,
      ),
    );
  });

  Map<String, DictationHint> _boundedHints(
    Map<String, DictationHint> hints,
    Set<String> priority,
  ) {
    final paired = hints.keys.where((id) => hints[id]!.partner != null);
    final ordered = priority.followedBy(paired).followedBy(hints.keys);
    final saved = <String, DictationHint>{};
    // Reserve room for all 48 feature records even with maximum-length IDs.
    var budget = 112 * 1024;
    for (final id in ordered) {
      if (saved.containsKey(id)) continue;
      final hint = hints[id];
      if (hint == null) continue;
      final size =
          id.length + (hint.partner?.length ?? 0) + hint.revision.length + 64;
      if (size > budget) break;
      saved[id] = hint;
      budget -= size;
      if (saved.length == _maxHints) break;
    }
    return saved;
  }

  Future<void> observe(
    DictationPlan plan,
    DictationTarget target,
    String epoch,
    Map<DictationFeature, Support> updates,
  ) => _enqueue(plan.provider, () async {
    // A setup started with a fresh listing can finish just after its expiry.
    // Compare the stored identity before pruning unconfirmed candidates.
    final current = await _load(plan.provider);
    if (epoch != current.epoch) return;
    final latest = current.hints[plan.fileId];
    if (latest?.revision != plan.hint?.revision) return;
    if (latest != null &&
        !latest.includes(plan.provider, plan.fileId, target.id)) {
      return;
    }
    final key = plan.key(target);
    final results = Map.of(current.results);
    final features = <DictationFeature, FeatureResult>{...?results.remove(key)};
    if (updates[DictationFeature.stream] == Support.unsupported) {
      features.clear();
    }
    final now = _now();
    for (final entry in updates.entries) {
      if (entry.value == Support.unknown) continue;
      features[entry.key] = (support: entry.value, time: now);
    }
    results[key] = features;
    if (results.length > _maxEntries) results.remove(results.keys.first);
    await _save(
      plan.provider,
      DictationEvidence(
        epoch: epoch,
        hints: current.hints,
        catalogTime: current.catalogTime,
        results: results,
      ).forUse(plan.provider),
    );
  });

  Future<void> _save(RemoteProviderId provider, DictationEvidence state) async {
    final raw = jsonEncode({
      'epoch': state.epoch,
      'at': state.catalogTime?.millisecondsSinceEpoch,
      'hints': {
        for (final entry in state.hints.entries)
          entry.key: {
            'partner': entry.value.partner,
            'revision': entry.value.revision,
            'direct': entry.value.direct,
          },
      },
      'results': {
        for (final entry in state.results.entries)
          entry.key: {
            for (final feature in entry.value.entries)
              feature.key.name:
                  feature.value.time.millisecondsSinceEpoch *
                  (feature.value.support == Support.supported ? 1 : -1),
          },
      },
    });
    if (raw.length <= _maxBytes) {
      await _storage.write(key: storageKey(provider), value: raw);
    }
  }

  Future<void> _enqueue(
    RemoteProviderId provider,
    Future<void> Function() work,
  ) {
    final next = (_writes[provider] ?? Future<void>.value()).then(
      (_) => DictationLease.serialize(storageKey(provider), work),
    );
    final tail = next.catchError((Object _) {});
    _writes[provider] = tail;
    unawaited(
      tail.then((_) {
        if (identical(_writes[provider], tail)) _writes.remove(provider);
      }),
    );
    return next;
  }
}
