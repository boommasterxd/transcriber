import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transcriber/services/desktop/paste_grant.dart';
import 'package:transcriber/services/storage/desktop_reset.dart';
import 'package:transcriber/services/storage/storage_paths.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const storage = FlutterSecureStorage();
  const audio = '77c47ba6-51b0-459e-9799-9f4d84e1a941.wav';
  late Directory root;
  late StoragePaths paths;
  late File database;
  late File preferences;
  late DesktopReset reset;

  setUp(() async {
    _preparePreferences();
    root = await Directory.systemTemp.createTemp('desktop-reset-');
    paths = StoragePaths(
      supportRoot: await Directory(p.join(root.path, 'support')).create(),
      cacheRoot: await Directory(p.join(root.path, 'cache')).create(),
    );
    database = await File(p.join(paths.supportRoot.path, 'transcriber.sqlite'))
        .create();
    preferences = File(
      p.join(paths.supportRoot.path, 'shared_preferences.json'),
    );
    reset = DesktopReset(paths: () async => paths, disableLogin: () async {});
  });
  tearDown(() => root.delete(recursive: true));

  test(
    'only confirmed reset removes app files and prevents legacy reimport',
    () async {
      final retained = await paths.retainedAudioDir();
      final copy = await File(p.join(retained.path, audio)).create();
      final other = await File(p.join(retained.path, 'export.txt')).create();
      final original = await File(p.join(root.path, audio)).create();
      final recording = await paths.recordingCacheDir();
      final temp = await File(p.join(recording.path, 'recording_123_$audio'))
          .create();
      await preferences.writeAsString('{"flutter.notes":"legacy"}');
      await reset.resume();
      expect(await database.exists(), isTrue);
      expect(await storage.containsKey(key: 'api_key_google'), isTrue);
      await reset.begin();
      await reset.resume();
      expect(await database.exists(), isFalse);
      expect(await copy.exists(), isFalse);
      expect(await temp.exists(), isFalse);
      expect(await original.exists(), isTrue);
      expect(await other.exists(), isTrue);
      expect(await storage.readAll(), {'unrelated': 'keep'});
      expect(await preferences.exists(), isFalse);
      await database.create();
      await reset.resume();
      expect(await database.exists(), isTrue);
    },
  );

  test('a confirmed reset resumes even with malformed preferences', () async {
    await reset.begin();
    await preferences.writeAsString('{"flutter.notes":');
    await reset.resume();

    expect(await preferences.exists(), isFalse);
    expect(await database.exists(), isFalse);
  });

  test('a legacy confirmation resumes before importing old notes', () async {
    SharedPreferences.setMockInitialValues({
      'reset.confirmed.v1': true,
      'notes': 'legacy',
    });

    await reset.resume();

    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    expect(await database.exists(), isFalse);
  });

  if (!Platform.isWindows) {
    test(
      'an interrupted reset retries without following an audio directory link',
      () async {
        final external = await Directory(p.join(root.path, 'external'))
            .create();
        final original = await File(p.join(external.path, audio)).create();
        final link = await Link(p.join(paths.cacheRoot.path, 'shared'))
            .create(external.path);
        await reset.begin();
        await expectLater(reset.resume(), throwsA(isA<FileSystemException>()));
        expect(await original.exists(), isTrue);
        expect(await database.exists(), isTrue);
        await link.delete();
        await reset.resume();
        expect(await database.exists(), isFalse);
        expect(await original.exists(), isTrue);
      },
    );
  }
}

void _preparePreferences() {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({
    'api_key_google': 'fixture',
    'speech_preferences_v1': 'fixture',
    'dictation_v1_openai': 'fixture',
    'hf_token': 'fixture',
    if (Platform.isLinux) pasteGrantKey: 'fixture',
    'unrelated': 'keep',
  });
}
