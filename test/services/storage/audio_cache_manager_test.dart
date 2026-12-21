import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:transcriber/services/audio/wave_header.dart';
import 'package:transcriber/services/storage/audio_cache_manager.dart';
import 'package:transcriber/services/storage/bounded_audio_copy.dart';
import 'package:transcriber/services/storage/managed_audio_file.dart';
import 'package:transcriber/services/storage/storage_paths.dart';
import 'package:uuid/data.dart';
import 'package:uuid/uuid.dart';
import 'package:uuid/rng.dart';

typedef _HarnessGetter = _AudioCacheTestHarness Function();

void main() {
  late _AudioCacheTestHarness harness;

  setUp(() async {
    harness = await _AudioCacheTestHarness.create();
  });

  tearDown(() => harness.dispose());

  _registerExternalPathSafetyTest(() => harness);
  _registerOwnershipTests(() => harness);
  _registerCleanupTests(() => harness);

  test('desktop opens process only a bounded private audio copy', () async {
    final manager = AudioCacheManager(
      paths: Future.value(harness.paths),
      maximumFileBytes: 48,
    );
    final original = File(p.join(harness.externalRoot.path, 'VOICE.WAV'));
    final samples = [...waveHeader(4, 16000), 0, 0, 1, 0];
    await original.writeAsBytes(samples);
    final path = await manager.importDesktopFile(original.path);
    final audio = await manager.registerShared(path, name: 'VOICE.WAV');
    expect(audio.displayName, 'VOICE.WAV');
    expect(p.basename(audio.path), isNot(contains('VOICE')));
    expect(await File(path).readAsBytes(), samples);
    await manager.discard(audio);
    expect(await File(path).exists(), isFalse);
    expect(await original.readAsBytes(), samples);

    await original.writeAsString('A note renamed to audio');
    await expectLater(
      manager.importDesktopFile(original.path),
      throwsFormatException,
    );
    await original.writeAsBytes([...samples, 2]);
    await expectLater(
      manager.importDesktopFile(original.path),
      throwsA(isA<FileSystemException>()),
    );
    expect(await original.length(), 49);
    final cache = await harness.paths.sharedCacheDir();
    expect(await cache.list().isEmpty, isTrue);
  });

  test(
    'the copy worker never exceeds the limit or alters the source',
    () async {
      const cap = 256 * 1024 + 1;
      const samples = cap + 1 - 44;
      final source = File(p.join(harness.externalRoot.path, 'source.wav'));
      await source.writeAsBytes([
        ...waveHeader(samples, 16000),
        ...List.filled(samples, 3),
      ]);
      final target = File(p.join(harness.cacheRoot.path, 'copy.wav'));
      await expectLater(
        copyDesktopAudioWithinLimit(source, target, cap),
        throwsA(isA<FileSystemException>()),
      );
      expect(await target.length(), lessThanOrEqualTo(cap));
      expect(await source.length(), cap + 1);
      await copyDesktopAudioWithinLimit(source, target, cap + 1);
      expect(await target.readAsBytes(), await source.readAsBytes());
    },
  );
}

final class _AudioCacheTestHarness {
  _AudioCacheTestHarness({
    required this.root,
    required this.cacheRoot,
    required this.externalRoot,
    required this.paths,
    required this.manager,
    required this.now,
  });

  final Directory root;
  final Directory cacheRoot;
  final Directory externalRoot;
  final StoragePaths paths;
  final AudioCacheManager manager;
  final DateTime now;

  static Future<_AudioCacheTestHarness> create() async {
    final root = await Directory.systemTemp.createTemp(
      'transcriber-audio-cache-',
    );
    final supportRoot = Directory(p.join(root.path, 'support'));
    final cacheRoot = Directory(p.join(root.path, 'cache'));
    final externalRoot = Directory(p.join(root.path, 'external'));
    await supportRoot.create(recursive: true);
    await cacheRoot.create(recursive: true);
    await externalRoot.create(recursive: true);

    final paths = StoragePaths(supportRoot: supportRoot, cacheRoot: cacheRoot);
    final now = DateTime.utc(2026, 8, 28, 12);
    final manager = AudioCacheManager(
      paths: Future.value(paths),
      now: () => now,
      uuid: Uuid(goptions: GlobalOptions(MathRNG(seed: 7))),
      maximumFileBytes: 10,
      cacheQuotaBytes: 10,
      temporaryTtl: const Duration(hours: 24),
    );
    return _AudioCacheTestHarness(
      root: root,
      cacheRoot: cacheRoot,
      externalRoot: externalRoot,
      paths: paths,
      manager: manager,
      now: now,
    );
  }

  Future<void> dispose() async {
    if (await root.exists()) await root.delete(recursive: true);
  }
}

void _registerExternalPathSafetyTest(_HarnessGetter getHarness) {
  test('retained cleanup rejects a symbolic audio directory', () async {
    final harness = getHarness();
    final external = await Directory(
      p.join(harness.externalRoot.path, 'retained'),
    ).create();
    final source = await _writeAudio(external, 'source.wav', 4);
    final legacy = await _writeAudio(
      harness.externalRoot,
      'rec_1712345678901.wav',
      4,
    );
    final audio = await Link(p.join(harness.paths.supportRoot.path, 'audio'))
        .create(harness.externalRoot.path);

    for (final path in [
      p.join(audio.path, 'retained', 'source.wav'),
      p.join(audio.path, p.basename(legacy.path)),
    ]) {
      expect(await harness.manager.tryDeleteRetainedPath(path), isFalse);
    }
    expect(await source.length(), 4);
    expect(await legacy.length(), 4);
  });

  test('rejects path traversal and symlink sources', () async {
    final harness = getHarness();
    final source = await _writeAudio(harness.externalRoot, 'source.m4a', 4);
    final importDirectory = await harness.paths.importCacheDir();
    final link = Link(p.join(importDirectory.path, 'link.m4a'));
    await link.create(source.path);

    expect(
      harness.manager.registerShared(link.path),
      throwsA(isA<FileSystemException>()),
    );
    final traversal = p.join(
      importDirectory.path,
      '..',
      '..',
      '..',
      'external',
      'source.m4a',
    );
    expect(
      harness.manager.discard(
        ManagedAudioFile(path: traversal, ownership: AudioOwnership.temporary),
      ),
      completes,
    );
    expect(await source.exists(), isTrue);
  });
}

void _registerOwnershipTests(_HarnessGetter getHarness) {
  group('shared and recording ownership', () {
    test('validates native shared audio through a cache root alias', () async {
      final harness = getHarness();
      final alias = await Link(p.join(harness.root.path, 'cache-alias'))
          .create(harness.cacheRoot.path);
      final paths = StoragePaths(
        supportRoot: harness.paths.supportRoot,
        cacheRoot: Directory(alias.path),
      );
      final manager = AudioCacheManager(paths: Future.value(paths));
      final shared = await _writeAudio(
        await harness.paths.sharedCacheDir(),
        'native.wav',
        4,
      );
      final audio = await manager.registerShared(
        await shared.resolveSymbolicLinks(),
      );
      await manager.validate(audio);
    });
    _registerSharedOwnershipTest(getHarness);
  });
}

void _registerSharedOwnershipTest(_HarnessGetter getHarness) {
  test('accepts shared files only inside the shared cache directory', () async {
    final harness = getHarness();
    final sharedDirectory = await harness.paths.sharedCacheDir();
    final shared = await _writeAudio(sharedDirectory, 'shared.mp3', 4);
    final external = await _writeAudio(harness.externalRoot, 'external.mp3', 4);
    final registered = await harness.manager.registerShared(shared.path);

    expect(registered.ownership, AudioOwnership.temporary);
    expect(registered.path, shared.path);
    expect(
      harness.manager.registerShared(external.path),
      throwsA(isA<FileSystemException>()),
    );
  });
}

void _registerCleanupTests(_HarnessGetter getHarness) {
  group('cleanup', () {
    _registerActiveCleanupTest(getHarness);
    test(
      'a recording reserves its full size exactly once during imports',
      () async {
        final harness = getHarness();
        const capture = 32044;
        final samples = [...waveHeader(4, 16000), 0, 0, 1, 0];
        final manager = AudioCacheManager(
          paths: Future.value(harness.paths),
          cacheQuotaBytes: capture + samples.length,
          now: () => harness.now,
        );
        final source = File(p.join(harness.externalRoot.path, 'input.wav'));
        await source.writeAsBytes(samples);
        final path = await manager.recordingDestination();
        final release = await manager.reserveDesktopRecording(path, capture);
        final take = File(path);
        final shared = await harness.paths.sharedCacheDir();
        final active = await _writeAudio(shared, 'active.wav', 1);
        final audio = await manager.registerShared(active.path);
        manager.markActive(audio);
        try {
          await expectLater(
            manager.importDesktopFile(source.path),
            throwsA(isA<FileSystemException>()),
          );
          expect(await active.length(), 1);
          expect(await source.readAsBytes(), samples);
          manager.markInactive(audio);
          await take.writeAsBytes(waveHeader(0, 16000));
          await take.setLastModified(
            harness.now.subtract(const Duration(days: 2)),
          );
          final copy = await manager.importDesktopFile(source.path);
          expect(await active.exists(), isFalse);
          expect(await File(copy).readAsBytes(), samples);
          expect(await take.length(), 44);
        } finally {
          release();
        }
        await manager.cleanup();
        expect(await take.exists(), isFalse);
        expect(await source.readAsBytes(), samples);
      },
    );
  });
}

void _registerActiveCleanupTest(_HarnessGetter getHarness) {
  test('never evicts active files during TTL or quota cleanup', () async {
    final harness = getHarness();
    final directory = await harness.paths.importCacheDir();
    final active = await _writeAudio(directory, 'active.m4a', 6);
    final other = await _writeAudio(directory, 'other.m4a', 6);
    await active.setLastModified(harness.now.subtract(const Duration(days: 2)));
    await other.setLastModified(harness.now.subtract(const Duration(hours: 1)));
    final activeManaged = ManagedAudioFile(
      path: active.path,
      ownership: AudioOwnership.temporary,
    );
    harness.manager.markActive(activeManaged);

    await harness.manager.cleanup(enforceQuota: false);
    expect(await other.exists(), isTrue);
    await harness.manager.cleanup();

    expect(await active.exists(), isTrue);
    expect(await other.exists(), isFalse);
    harness.manager.markInactive(activeManaged);
  });
}

Future<File> _writeAudio(Directory directory, String name, int size) async {
  final file = File(p.join(directory.path, name));
  await file.writeAsBytes(List<int>.filled(size, 0));
  return file;
}
