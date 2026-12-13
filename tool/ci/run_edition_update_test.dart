import 'dart:convert';
import 'dart:io';

import 'test_report.dart';

const _suite = 'test/services/updates/github_releases_test.dart';

Future<void> main(List<String> arguments) async {
  try {
    final [planPath, report] = arguments;
    final plan = jsonDecode(await File(planPath).readAsString());
    final fullAlreadyTested = switch (plan) {
      {'mode': 'full'} => true,
      {'mode': 'selected', 'tests': final List tests} => tests.contains(_suite),
      {'mode': 'no-impact'} => false,
      _ => throw const FormatException('Invalid completed Dart test plan.'),
    };
    if (fullAlreadyTested) {
      stdout.writeln('Full update selection passed in the Dart test plan.');
    } else {
      await _runEdition('full', standard: false, report: report);
    }
    await _runEdition('standard', standard: true, report: report);
  } on Exception catch (error) {
    stderr.writeln('Cannot verify edition update selection: $error');
    exitCode = 1;
  }
}

Future<void> _runEdition(
  String edition, {
  required bool standard,
  required String report,
}) async {
  stdout.writeln('Testing $edition update selection.');
  final process = await Process.start('flutter', [
    'test',
    '--no-pub',
    '--dart-define=STANDARD_EDITION=$standard',
    '--reporter=expanded',
    '--file-reporter=json:$report',
    _suite,
  ], mode: ProcessStartMode.inheritStdio);
  final status = await process.exitCode;
  if (status != 0) {
    throw StateError('The $edition update selection test exited with $status.');
  }
  await validateTestReport(report, [_suite]);
  await File(report).delete();
}
