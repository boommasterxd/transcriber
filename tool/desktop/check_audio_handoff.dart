import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:transcriber/services/audio/wave_header.dart';

const fixtureVariable = 'TRANSCRIBER_AUDIO_HANDOFF_FIXTURE';
const audioCases = [
  (name: 'cold \u00e4udio.wav', text: 'Cold launch transcript.'),
  (name: 'warm \u00fcpload.wav', text: 'Second launch transcript.'),
];

Future<void> main(List<String> arguments) async {
  final disposableWindows =
      arguments.length == 2 && arguments.last == '--disposable-windows';
  if ((!Platform.isLinux && !Platform.isWindows) ||
      (arguments.length != 1 && !(Platform.isWindows && disposableWindows))) {
    stderr.writeln(
      'Usage: dart tool/desktop/check_audio_handoff.dart '
      '<test-bundle executable> [--disposable-windows]',
    );
    exitCode = 1;
    return;
  }
  try {
    if (Platform.isWindows &&
        !disposableWindows &&
        Platform.environment['RUNNER_ENVIRONMENT'] != 'github-hosted') {
      throw StateError('Use a disposable Windows session without Transcriber.');
    }
    if (Platform.isLinux && Platform.environment['DISPLAY'] == null) {
      throw StateError('Run under xvfb-run -a on Linux.');
    }
    final executable = await File(arguments.first).resolveSymbolicLinks();
    await _run(executable);
    stdout.writeln('Cold and second launch each opened one audio preview.');
  } on Object catch (error) {
    stderr.writeln('Audio handoff failed: $error');
    exitCode = 1;
  }
}

Future<void> _run(String executable) async {
  final temporary = Platform.isLinux ? Directory('/tmp') : Directory.systemTemp;
  final directory = await temporary.createTemp('transcriber-handoff-');
  Process? primary;
  Process? secondary;
  Process? bus;
  try {
    final fixture = directory.path;
    final environment = {fixtureVariable: fixture};
    if (Platform.isLinux) {
      bus = await Process.start('dbus-daemon', [
        '--session',
        '--nofork',
        '--print-address=1',
      ]);
      unawaited(bus.stderr.drain<void>());
      final address = await utf8.decoder
          .bind(bus.stdout)
          .transform(const LineSplitter())
          .first
          .timeout(const Duration(seconds: 5));
      environment.addAll(_linuxEnvironment(fixture, address));
    }
    final sources = await _createAudio(fixture);
    final originals = await Future.wait(sources.map(_digest));
    primary = await _launch(executable, sources.first, environment);
    await _waitForColdPreview(fixture, primary);
    secondary = await _launch(executable, sources.last, environment);
    await _requireExit(secondary, 'Second launch', seconds: 10);
    secondary = null;
    await File(p.join(fixture, 'warm-forwarded')).create();
    await _requireExit(primary, 'Primary instance', seconds: 22);
    primary = null;
    final report = File(p.join(fixture, 'result'));
    if (!await report.exists() || await report.readAsString() != 'passed') {
      throw StateError('Primary instance did not verify both previews.');
    }
    for (final (index, source) in sources.indexed) {
      if (await _digest(source) != originals[index]) {
        throw StateError('Source audio changed after dismissing its preview.');
      }
    }
  } on Object {
    final report = File(p.join(directory.path, 'result'));
    if (await report.exists()) stderr.writeln(await report.readAsString());
    rethrow;
  } finally {
    for (final process in [secondary, primary, bus].nonNulls) {
      await _stop(process);
    }
    await directory.delete(recursive: true);
  }
}

Map<String, String> _linuxEnvironment(String fixture, String address) => {
  'HOME': fixture,
  'XDG_RUNTIME_DIR': fixture,
  'XDG_CONFIG_HOME': p.join(fixture, 'config'),
  'XDG_DATA_HOME': p.join(fixture, 'data'),
  'XDG_CACHE_HOME': p.join(fixture, 'cache'),
  'DBUS_SESSION_BUS_ADDRESS': address,
  'AT_SPI_BUS_ADDRESS': '',
  'GDK_BACKEND': 'x11',
  'GSETTINGS_BACKEND': 'memory',
  'LIBGL_ALWAYS_SOFTWARE': '1',
};

Future<List<File>> _createAudio(String directory) async {
  final sources = <File>[];
  for (final (index, scenario) in audioCases.indexed) {
    final samples = ByteData(4096);
    final amplitude = 512 * (index + 1);
    for (var offset = 0; offset < samples.lengthInBytes; offset += 2) {
      final value = offset % 64 < 32 ? amplitude : -amplitude;
      samples.setInt16(offset, value, Endian.little);
    }
    final file = File(p.join(directory, scenario.name));
    await file.writeAsBytes([
      ...waveHeader(samples.lengthInBytes, 16000),
      ...samples.buffer.asUint8List(),
    ]);
    sources.add(file);
  }
  return sources;
}

Future<Digest> _digest(File file) => sha256.bind(file.openRead()).first;

Future<Process> _launch(
  String executable,
  File source,
  Map<String, String> environment,
) async {
  final process = await Process.start(
    executable,
    [source.path],
    workingDirectory: p.dirname(executable),
    environment: environment,
  );
  unawaited(process.stdout.drain<void>());
  unawaited(process.stderr.drain<void>());
  return process;
}

Future<void> _waitForColdPreview(String fixture, Process primary) async {
  final ready = File(p.join(fixture, 'cold-ready'));
  final clock = Stopwatch()..start();
  while (clock.elapsed < const Duration(seconds: 25)) {
    final status = await primary.exitCode.timeout(
      const Duration(milliseconds: 50),
      onTimeout: () => -1,
    );
    if (status != -1) throw StateError('Primary instance exited ($status).');
    if (ready.existsSync()) return;
  }
  throw StateError('Cold audio preview did not open.');
}

Future<void> _requireExit(
  Process process,
  String stage, {
  required int seconds,
}) async {
  final code = await process.exitCode.timeout(
    Duration(seconds: seconds),
    onTimeout: () => throw StateError('$stage timed out.'),
  );
  if (code != 0) throw StateError('$stage exited with status $code.');
}

Future<void> _stop(Process process) async {
  final exited = await process.exitCode
      .then((_) => true)
      .timeout(const Duration(milliseconds: 1), onTimeout: () => false);
  if (exited) return;
  process.kill();
  await process.exitCode.timeout(
    const Duration(seconds: 2),
    onTimeout: () {
      process.kill(ProcessSignal.sigkill);
      return process.exitCode.timeout(const Duration(seconds: 2));
    },
  );
}
