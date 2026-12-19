import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transcriber/app_bootstrap.dart';
import 'package:transcriber/data/database/app_database.dart';
import 'package:transcriber/data/models/app_settings.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/data/models/transcript_note.dart';
import 'package:transcriber/data/repositories/settings_repository.dart';
import 'package:transcriber/main.dart' as application;
import 'package:transcriber/services/storage/audio_cache_manager.dart';
import 'package:transcriber/services/storage/storage_paths.dart';
import 'package:transcriber/state/app_shutdown.dart';
import 'package:transcriber/ui/screens/share/share_overlay_sheet.dart';
import 'package:transcriber/ui/screens/share/widgets/share_result_body.dart';

import '../../tool/desktop/check_audio_handoff.dart'
    show audioCases, fixtureVariable;

// Build as an alternate Dart target, never as the packaged release.
Future<void> main() async {
  final directory = Platform.environment[fixtureVariable];
  if (directory == null || !p.isAbsolute(directory)) {
    exit(2);
  }
  final report = File(p.join(directory, 'result'));
  try {
    final fixture = _HandoffFixture(directory);
    await fixture.load();
    await http.runWithClient(fixture.run, () => MockClient(fixture.respond));
  } on Object catch (error) {
    await report.writeAsString('Preview fixture failed: $error');
    exit(1);
  }
}

class _HandoffFixture {
  _HandoffFixture(this.directory);

  final String directory;
  final _expectedAudio = <String>[];
  int _uploads = 0;
  String? _unexpectedUpload;

  Future<void> load() async {
    for (final scenario in audioCases) {
      final source = File(p.join(directory, scenario.name));
      _expectedAudio.add(latin1.decode(await source.readAsBytes()));
    }
  }

  Future<http.Response> respond(http.Request request) async {
    if (request.method == 'POST' &&
        request.url.toString() ==
            'https://api.openai.com/v1/audio/transcriptions') {
      final index = _uploads++;
      if (index >= _expectedAudio.length ||
          !latin1.decode(request.bodyBytes).contains(_expectedAudio[index])) {
        _unexpectedUpload = 'Unexpected, duplicated or out-of-order audio.';
        return http.Response('Unexpected audio.', 400);
      }
      return http.Response(
        jsonEncode({'text': audioCases[index].text}),
        200,
        headers: {'content-type': 'application/json'},
      );
    }
    return http.Response('Offline fixture.', 503);
  }

  Future<AppBootstrapData> _bootstrap() async {
    final database = AppDatabase(NativeDatabase.memory());
    const settings = AppSettings(
      onboarded: true,
      transcription: TranscriptionSettings(provider: RemoteProviderId.openai),
      summary: SummarySettings(enabled: false),
    );
    try {
      await SettingsRepository(database).save(settings);
      return AppBootstrapData(
        database: database,
        settings: settings,
        connections: const {RemoteProviderId.openai: true},
        notes: const [],
        cacheManager: AudioCacheManager(
          paths: Future.value(
            StoragePaths(
              supportRoot: Directory(p.join(directory, 'support')),
              cacheRoot: Directory(p.join(directory, 'audio-cache')),
            ),
          ),
        ),
        lifecycle: (
          ownsDatabase: true,
          runMaintenance: null,
          recoverPendingAudioDeletes: false,
        ),
      );
    } on Object {
      await database.close();
      rethrow;
    }
  }

  Future<void> run() async {
    WidgetsFlutterBinding.ensureInitialized();
    FlutterSecureStorage.setMockInitialValues({'api_key_openai': 'fixture'});
    SharedPreferences.setMockInitialValues({});
    await application.bootstrapApplication(loadBootstrap: _bootstrap);

    final cold = await _preview(0);
    final container = ProviderScope.containerOf(cold, listen: false);
    await File(p.join(directory, 'cold-ready')).create();
    await _waitFor('second launch to forward the file', () {
      return File(p.join(directory, 'warm-forwarded')).existsSync();
    });
    if (!cold.mounted ||
        ModalRoute.isCurrentOf(cold) != true ||
        _uploads != 1) {
      throw StateError('Second launch interrupted the first preview.');
    }
    await Navigator.of(cold).maybePop();

    final warm = await _preview(1, previous: cold);
    await Navigator.of(warm).maybePop();
    await _waitForIdle(warm);
    await File(p.join(directory, 'result')).writeAsString('passed');
    await container.read(closeBootstrappedAppProvider)();
  }

  Future<Element> _preview(int index, {Element? previous}) async {
    Element? found;
    await _waitFor('${audioCases[index].name} preview', () {
      if (previous != null &&
          previous.mounted &&
          ModalRoute.isCurrentOf(previous) == true) {
        return false;
      }
      final sheet = _currentWidget<ShareSheetContent>();
      final result = _currentWidget<ShareResultBody>();
      if (sheet == null || result == null) return false;
      final preview = result.widget as ShareResultBody;
      final audio = (sheet.widget as ShareSheetContent).audio;
      if (preview.pending != null) return false;
      final path = audio.path;
      final transcript = preview.note.transcript
          .map((line) => line.text)
          .join(' ');
      if (transcript != audioCases[index].text) {
        throw StateError('Preview did not display the expected transcript.');
      }
      if (preview.note.source != NoteSource.shared) {
        throw StateError('Preview did not identify the audio as shared.');
      }
      if (!p.isWithin(p.join(directory, 'audio-cache'), path)) {
        throw StateError('Preview did not use an isolated working copy.');
      }
      if (_uploads != index + 1) {
        throw StateError('Preview used an unexpected number of uploads.');
      }
      found = result;
      return true;
    });
    return found!;
  }

  Future<void> _waitForIdle(Element warm) async {
    final quiet = Stopwatch();
    final shared = Directory(p.join(directory, 'audio-cache', 'shared'));
    await _waitFor('both previews to close with no duplicate', () {
      final idle =
          !warm.mounted &&
          _currentWidget<ShareSheetContent>() == null &&
          shared.listSync().isEmpty;
      if (!idle) {
        quiet
          ..stop()
          ..reset();
        return false;
      }
      // Observe after dismissal so an extra queued launch can surface.
      quiet.start();
      return quiet.elapsed >= const Duration(milliseconds: 500);
    });
  }

  Future<void> _waitFor(String description, bool Function() condition) async {
    final timer = Stopwatch()..start();
    while (timer.elapsed < const Duration(seconds: 15)) {
      final failure = _unexpectedUpload;
      if (failure != null) throw StateError(failure);
      if (condition()) return;
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    throw StateError('Timed out waiting for $description.');
  }
}

Element? _currentWidget<T extends Widget>() {
  Element? found;
  void visit(Element element) {
    if (found != null) return;
    if (element.widget is T && ModalRoute.isCurrentOf(element) == true) {
      found = element;
      return;
    }
    element.visitChildren(visit);
  }

  final root = WidgetsBinding.instance.rootElement;
  if (root != null) visit(root);
  return found;
}
