import 'package:analyzer/dart/ast/ast.dart';
import 'package:path/path.dart' as p;

enum _Layer { entry, ui, state, services, core, persistence, domain, edition }

const _allowedDependencies = <_Layer, Set<_Layer>>{
  _Layer.entry: {..._Layer.values},
  _Layer.ui: {
    _Layer.state,
    _Layer.services,
    _Layer.core,
    _Layer.persistence,
    _Layer.domain,
    _Layer.edition,
  },
  _Layer.state: {
    _Layer.services,
    _Layer.core,
    _Layer.persistence,
    _Layer.domain,
    _Layer.edition,
  },
  _Layer.services: {
    _Layer.core,
    _Layer.persistence,
    _Layer.domain,
    _Layer.edition,
  },
  _Layer.core: {_Layer.domain, _Layer.edition},
  _Layer.persistence: {_Layer.domain, _Layer.edition},
  _Layer.domain: {_Layer.edition},
  _Layer.edition: {},
};

List<String> dartArchitectureViolations(Map<String, CompilationUnit> units) {
  if (units.isEmpty) return ['No Dart application libraries found.'];
  final paths = units.keys.toList()..sort();
  final layers = {for (final path in paths) path: _layerOf(path)};
  final graph = <String, Set<String>>{};
  final violations = <String>[];
  for (final path in paths) {
    if (layers[path] == null) {
      violations.add('$path has no architecture layer.');
    }
    final targets = _localTargets(path, units[path]!);
    graph[path] = targets.where(units.containsKey).toSet();
    for (final target in targets) {
      final violation = _checkDependency(path, target, layers);
      if (violation != null) violations.add(violation);
    }
  }
  return [...violations, ..._ImportCycles(graph).violations()];
}

_Layer? _layerOf(String path) => switch (p.posix.split(path)) {
  ['lib', _] => _Layer.entry,
  ['lib', 'ui', ...] => _Layer.ui,
  ['lib', 'state', ...] => _Layer.state,
  ['lib', 'services', ...] => _Layer.services,
  ['lib', 'core', 'edition.dart'] => _Layer.edition,
  ['lib', 'core', ...] => _Layer.core,
  ['lib', 'data', 'database' || 'repositories', ...] => _Layer.persistence,
  ['lib', 'data', 'catalog' || 'models', ...] => _Layer.domain,
  _ => null,
};

Set<String> _localTargets(String source, CompilationUnit unit) => {
  for (final literal in _dependencyUris(unit))
    ?_localTarget(source, literal.stringValue),
};

Iterable<StringLiteral> _dependencyUris(CompilationUnit unit) sync* {
  for (final directive in unit.directives) {
    if (directive is NamespaceDirective) {
      yield directive.uri;
      for (final configuration in directive.configurations) {
        yield configuration.uri;
      }
    } else if (directive is PartDirective) {
      yield directive.uri;
    }
  }
}

String? _localTarget(String source, String? value) {
  if (value == null) return null;
  final uri = Uri.tryParse(value);
  if (uri == null) return value;
  final segments = uri.pathSegments;
  if (uri.scheme == 'package' && segments.firstOrNull == 'transcriber') {
    return p.posix.normalize(p.posix.joinAll(['lib', ...segments.skip(1)]));
  }
  if (uri.scheme == 'file' || uri.hasAuthority || uri.path.startsWith('/')) {
    return value;
  }
  if (uri.hasScheme) return null;
  return p.posix.normalize(
    p.posix.joinAll([p.posix.dirname(source), ...segments]),
  );
}

String? _checkDependency(
  String source,
  String target,
  Map<String, _Layer?> layers,
) {
  if (!layers.containsKey(target)) {
    return '$source depends on $target outside the Dart application inventory.';
  }
  final from = layers[source];
  final to = layers[target];
  if (from == null || to == null || from == to) return null;
  if (!_allowedDependencies[from]!.contains(to)) {
    return '$source (${from.name}) must not depend on $target (${to.name}).';
  }
  return null;
}

class _ImportCycles {
  _ImportCycles(this._graph);

  final Map<String, Set<String>> _graph;
  final _visited = <String>{};
  final _active = <String, int>{};
  final _path = <String>[];
  final _violations = <String>[];

  List<String> violations() {
    for (final path in _graph.keys) {
      _visit(path);
    }
    return _violations;
  }

  void _visit(String path) {
    if (_active[path] case final start?) {
      final cycle = [..._path.skip(start), path].join(' -> ');
      _violations.add('Dart dependency cycle: $cycle.');
      return;
    }
    if (!_visited.add(path)) return;
    _active[path] = _path.length;
    _path.add(path);
    for (final target in _graph[path]!) {
      _visit(target);
    }
    _path.removeLast();
    _active.remove(path);
  }
}
