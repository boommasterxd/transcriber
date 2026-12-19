import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:transcriber/data/models/app_release.dart';
import 'package:transcriber/services/updates/appimage_delta.dart';
import 'package:transcriber/services/updates/desktop_download.dart';
import 'package:transcriber/services/updates/desktop_installer.dart';
import 'package:transcriber/services/updates/github_releases.dart';

void main() {
  const size = imageBlockSize;
  final bytes = Uint8List(size * 3)..[size + 1] = 9;
  final release = AppRelease(
    version: '1.2.3',
    published: DateTime.utc(2026),
    bytes: bytes.length,
    digest: sha256.convert(bytes).toString(),
    package: ReleasePackage.appImage,
  );
  final name = release.desktopDownload!.pathSegments.last;
  late Directory cache;
  late File original;

  setUp(() async {
    cache = await Directory.systemTemp.createTemp('desktop-download-');
    original = await File('${cache.path}/custom.AppImage')
        .writeAsBytes(Uint8List(bytes.length));
  });
  tearDown(() async {
    await cache.delete(recursive: true);
  });

  test('only fetches changed bytes and preserves a concurrent external update', () async {
    final hashes = <int>[
      for (var i = 0; i < bytes.length; i += size)
        ...sha256.convert(bytes.sublist(i, i + size)).bytes,
    ];
    final ranges = <String?>[];
    final client = MockClient((request) async {
      final file = request.url.pathSegments.last;
      if (file == 'SHA256SUMS-linux') {
        return http.Response(
          '${release.digest} *$name\n${sha256.convert(hashes)} *$name.blocks\n',
          200,
        );
      }
      if (file == '$name.blocks') return http.Response.bytes(hashes, 200);
      ranges.add(request.headers['range']);
      return http.Response.bytes(
        bytes.sublist(size, 2 * size),
        206,
        headers: {
          'content-range': 'bytes $size-${2 * size - 1}/${bytes.length}',
        },
      );
    });
    final old = await sha256File(original);
    final download = DesktopDownload(release, (_) {}, client: client);
    final result = await download.fetch(image: original, cache: cache);
    expect(ranges, ['bytes=$size-${2 * size - 1}']);
    expect(await sha256File(result), release.digest);
    if (!Platform.isLinux) return;
    await original.writeAsString('changed');
    expect(
      (await Process.run('/usr/bin/chmod', ['700', original.path])).exitCode,
      0,
    );
    await expectLater(
      replaceAppImage(original, result, release, old),
      throwsA(UpdateFailure.invalid),
    );
    expect(await original.readAsString(), 'changed');
    await replaceAppImage(
      original,
      result,
      release,
      await sha256File(original),
    );
    expect(await sha256File(original), release.digest);
  });

  test(
    'refuses corrupt content and cleans up the incomplete download',
    () async {
      final client = MockClient(
        (request) async => request.url.path.endsWith(name)
            ? http.Response.bytes(Uint8List(bytes.length), 200)
            : http.Response('${release.digest} *$name\n', 200),
      );
      final task = DesktopDownload(release, (_) {}, client: client);
      await expectLater(
        task.fetch(cache: cache),
        throwsA(UpdateFailure.invalid),
      );
      expect((await cache.list().toList()).single.path, original.path);
    },
  );
}
