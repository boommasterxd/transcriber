import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/quality/dart_architecture.dart';

List<String> check(Map<String, String> sources) => dartArchitectureViolations({
  for (final entry in sources.entries)
    entry.key: parseString(content: entry.value, path: entry.key).unit,
});

void main() {
  test('allows downward dependencies and a library with a part', () {
    final violations = check({
      'lib/ui/view.dart': "import 'package:transcriber/state/view_state.dart';",
      'lib/state/view_state.dart': "import '../data/models/model.dart';",
      'lib/data/models/model.dart': "part 'member.dart';",
      'lib/data/models/member.dart': "part of 'model.dart';",
    });

    expect(violations, isEmpty);
  });

  test('rejects upward dependencies in conditional exports', () {
    final violations = check({
      'lib/data/models/model.dart':
          "export 'fallback.dart' if (dart.library.io) '../../ui/view.dart';",
      'lib/data/models/fallback.dart': 'class Model {}',
      'lib/ui/view.dart': 'class View {}',
    });

    expect(violations, [
      'lib/data/models/model.dart (domain) must not depend on '
          'lib/ui/view.dart (ui).',
    ]);
  });

  test('rejects cycles between libraries in the same layer', () {
    final violations = check({
      'lib/state/a.dart': "export 'b.dart';",
      'lib/state/b.dart': "import 'package:transcriber/state/a.dart';",
    });

    expect(violations, [
      'Dart dependency cycle: lib/state/a.dart -> lib/state/b.dart -> '
          'lib/state/a.dart.',
    ]);
  });

  test('rejects an incomplete application inventory', () {
    expect(check({'lib/main.dart': "import '../tool/fixture.dart';"}), [
      'lib/main.dart depends on tool/fixture.dart outside the Dart application inventory.',
    ]);
    expect(check({}), ['No Dart application libraries found.']);
  });
}
