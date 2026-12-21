import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/quality/check_code_quality.dart';
import '../../../tool/quality/dart_function_metrics.dart';

const _fixture = 'lib/fixture.dart';
const _empty = 'lib/empty.dart';
const _boundary = [
  {'metricsId': 'cyclomatic-complexity', 'value': 20},
  {'metricsId': 'lines-of-code', 'value': 100},
  {'metricsId': 'maximum-nesting-level', 'value': 4},
];

void main() {
  late Directory directory;
  late String report;
  setUp(() {
    directory = Directory.systemTemp.createTempSync('quality-metrics-');
    report = '${directory.path}/metrics.json';
  });
  tearDown(() => directory.deleteSync(recursive: true));

  List<String> checkReport(
    List<Map<String, Object>> records,
    Map<String, Map<String, int>> expected,
  ) => _checkReport(report, records, expected);

  List<String> check(List<Map<String, Object>> metrics) => checkReport(
    [
      _record(_fixture, {'run': _function(0, metrics)}),
    ],
    const {
      _fixture: {'run': 0},
    },
  );

  test('accepts every DCL metric at its exact unchanged limit', () {
    expect(check(_boundary), isEmpty);
  });
  for (final metric in _boundary) {
    final id = metric['metricsId']! as String;
    test('fails closed when DCL omits $id', () {
      expect(check(_boundary.where((entry) => entry != metric).toList()), [
        contains('$id is missing'),
      ]);
    });
    test('fails $id above its limit', () {
      final above = [
        for (final entry in _boundary)
          if (entry == metric)
            {...entry, 'value': (entry['value']! as int) + 1}
          else
            entry,
      ];
      expect(check(above), [contains('$id is ')]);
    });
  }
  test('fails closed when a metric is duplicated or negative', () {
    expect(check([..._boundary, _boundary.first]), [contains('is duplicated')]);
    expect(
      check([
        {..._boundary.first, 'value': -1},
        ..._boundary.skip(1),
      ]),
      [contains('is invalid')],
    );
  });
  test('an empty DCL report cannot pass quality enforcement', () {
    expect(checkReport([], const {}), ['DCL reported no source records.']);
  });

  test('requires every source record, including files without functions', () {
    const expected = {
      _fixture: {'run': 0, 'keep': 20},
      _empty: <String, int>{},
    };
    final keep = _function(20, _boundary);
    final present = _record(_fixture, {
      'run': _function(0, _boundary),
      'keep': keep,
    });
    expect(checkReport([present, _record(_empty, {})], expected), isEmpty);
    expect(checkReport([present], expected), [
      '$_empty is missing from the DCL report.',
    ]);
    expect(
      checkReport([
        _record(_fixture, {'keep': keep}),
        _record(_empty, {}),
      ], expected),
      ['$_fixture|run at offset 0 is missing from DCL.'],
    );
  });

  test(
    'enforces source limits when DCL merges same-name declarations',
    () => _checkNameCollision(report),
  );
}

void _checkNameCollision(String report) {
  final blankLines = List.filled(100, '').join('\n');
  final source =
      'class Fixture {\n'
      '  int get value {\n$blankLines\n'
      '    { { { { return 0; } } } }\n'
      '  }\n'
      '  set value(int value) {}\n'
      '}';
  final parsed = parseString(content: source);
  final checked = checkDartFunctions(parsed.unit, parsed.lineInfo, _fixture);
  final expected = {_fixture: checked.dclFunctions};
  final setterOffset = source.indexOf('set value');
  final getterOffset = source.indexOf('int get value');

  expect(
    _checkReport(report, [
      _record(_fixture, {'Fixture.value': _function(setterOffset, _boundary)}),
    ], expected),
    isEmpty,
  );
  expect(
    _checkReport(report, [
      _record(_fixture, {'Fixture.value': _function(getterOffset, _boundary)}),
    ], expected),
    [contains('Fixture.value at offset $setterOffset is missing')],
  );
  expect(checked.violations, [
    contains('value@2:3 has lines of code'),
    contains('value@2:3 has maximum nesting level 5'),
  ]);
}

List<String> _checkReport(
  String report,
  List<Map<String, Object>> records,
  Map<String, Map<String, int>> expected,
) {
  File(report).writeAsStringSync(jsonEncode({'records': records}));
  return checkDclMetrics(report, expected);
}

Map<String, Object> _record(String path, Map<String, Object> functions) => {
  'path': path,
  'functions': functions,
};

Map<String, Object> _function(int offset, List<Map<String, Object>> metrics) =>
    {
      'codeSpan': {
        'start': {'offset': offset},
      },
      'metrics': metrics,
    };
