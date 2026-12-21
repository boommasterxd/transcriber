import '../models/remote_provider.dart';
import 'dictation_mode.dart';
import 'dictation_plan.dart';

typedef FeatureResult = ({Support support, DateTime time});
typedef FeatureMap = Map<DictationFeature, FeatureResult>;

/// A bounded snapshot shared by the picker, keyboard and accessibility engine.
/// Only explicit endpoint refusals have negative entries.
final class DictationEvidence {
  const DictationEvidence({
    this.hints = const {},
    this.results = const {},
    this.catalogTime,
    this.epoch = '',
  });

  final Map<String, DictationHint> hints;
  final Map<String, FeatureMap> results;
  final DateTime? catalogTime;
  final String epoch;

  static const catalogLifetime = Duration(hours: 24);
  static const negativeLifetime = Duration(hours: 1);

  /// New provider metadata supersedes the old route, including observations
  /// that would otherwise silently reappear if an alias were reused later.
  DictationEvidence withCatalog(
    RemoteProviderId provider,
    Map<String, DictationHint> listing,
    DateTime time,
  ) {
    final retained = <String, FeatureMap>{};
    for (final entry in results.entries) {
      final route = DictationPlan.routeOf(entry.key);
      if (route == null) continue;
      final hint = listing[route.file];
      if (hint == null || route.revision != hint.revision) continue;
      if (!hint.includes(provider, route.file, route.endpoint)) continue;
      retained[entry.key] = entry.value;
    }
    return DictationEvidence(
      epoch: epoch,
      catalogTime: time,
      hints: listing,
      results: Map.unmodifiable(retained),
    );
  }

  DictationEvidence forUse(RemoteProviderId provider) {
    if (catalogTime != null) return this;
    return DictationEvidence(
      epoch: epoch,
      hints: observedHints(provider),
      results: results,
    );
  }

  /// Preserve the endpoint that produced evidence, never its untried siblings.
  /// A refusal can only keep a route for the lifetime of that refusal.
  Map<String, DictationHint> observedHints(RemoteProviderId provider) {
    final observed = <String, DictationHint>{};
    for (final entry in results.entries) {
      if (!entry.value.containsKey(DictationFeature.stream)) continue;
      final route = DictationPlan.routeOf(entry.key);
      if (route == null) continue;
      final hint = hints[route.file];
      if (hint == null || hint.revision != route.revision) continue;
      if (!hint.includes(provider, route.file, route.endpoint)) continue;
      final prior = observed[route.file];
      observed[route.file] = DictationHint(
        revision: hint.revision,
        partner: route.endpoint == hint.partner ? hint.partner : prior?.partner,
        direct:
            (route.endpoint == route.file && hint.direct) ||
            prior?.direct == true,
      );
    }
    return Map.unmodifiable(observed);
  }

  DictationPlan plan(
    RemoteProviderId provider,
    String id,
    DictationProfile profile,
  ) => DictationPlan(provider, id, profile, hint: hints[id]);

  Support read(
    DictationPlan plan,
    DictationTarget target,
    DictationFeature feature,
  ) => results[plan.key(target)]?[feature]?.support ?? Support.unknown;

  Iterable<DictationTarget> routes(DictationPlan plan) sync* {
    for (final target in plan.candidates) {
      if (!target.mode.streamsAudio) {
        yield target;
        return;
      }
      // Output timing is an observation, not permission to send new
      // options on the next connection to this model.
      final mode =
          read(plan, target, DictationFeature.lowDelay) == Support.unsupported
          ? DictationMode.turns
          : target.mode;
      final effective = (id: target.id, mode: mode, smart: target.smart);
      if (target.smart &&
          read(plan, effective, DictationFeature.smartMode) ==
              Support.unsupported) {
        continue;
      }
      if (read(plan, effective, DictationFeature.stream) !=
          Support.unsupported) {
        yield effective;
      }
    }
  }

  /// A negotiated socket can accept audio before we know when text arrives.
  DictationTarget display(DictationPlan plan) {
    final route = routes(plan).first;
    if (!route.mode.streamsAudio) {
      if (plan.hint == null &&
          plan.provider == RemoteProviderId.google &&
          plan.candidates.first == route) {
        return (id: plan.fileId, mode: DictationMode.pending, smart: false);
      }
      return route;
    }
    if (!plan.documented(route) &&
        read(plan, route, DictationFeature.stream) != Support.supported) {
      return (id: plan.fileId, mode: DictationMode.pending, smart: false);
    }
    return effective(plan, route);
  }

  DictationTarget effective(DictationPlan plan, DictationTarget route) {
    if (!route.mode.streamsAudio) return route;
    final continuous = read(plan, route, DictationFeature.continuous);
    if (continuous == Support.supported) {
      return (id: route.id, mode: DictationMode.live, smart: route.smart);
    }
    if (!plan.documented(route) &&
        read(plan, route, DictationFeature.finalText) != Support.supported) {
      return (id: route.id, mode: DictationMode.streaming, smart: route.smart);
    }
    if (!plan.documented(route) || continuous == Support.unsupported) {
      return (id: route.id, mode: DictationMode.turns, smart: route.smart);
    }
    return route;
  }

  static bool fresh(DateTime now, DateTime time, Duration lifetime) {
    final age = now.difference(time);
    return !age.isNegative && age < lifetime;
  }
}
