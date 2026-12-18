import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:transcriber/core/edition.dart';
import 'package:transcriber/data/models/app_release.dart';
import 'package:transcriber/services/updates/github_releases.dart';

final _hash = 'a' * 64;

Map<String, Object> _tag(String version) => {
  'draft': false,
  'prerelease': false,
  'tag_name': 'v$version',
  'published_at': '2026-01-01T00:00:00Z',
  'assets': [
    {
      'state': 'uploaded',
      'name': 'transcriber-$version-standard-android.apk',
      'size': 3,
      'digest': 'sha256:$_hash',
      'browser_download_url': 'https://example.invalid/ignore',
    },
    {'state': 'uploaded', 'name': 'SHA256SUMS-standard'},
    {
      'state': 'uploaded',
      'name': 'transcriber-$version-android.apk',
      'size': 5,
    },
    {'state': 'uploaded', 'name': 'SHA256SUMS'},
  ],
};

void main() {
  test('desktop requires the matching asset and checksums', _desktopAssets);
  test(
    'compares stable tags numerically and refuses ambiguous release files',
    () {
      final duplicate = _tag('1.9.9');
      final assets = duplicate['assets']! as List;
      assets.add(assets[standardEdition ? 0 : 2]);
      final list = AppRelease.parse([
        _tag('1.10.0'),
        duplicate,
        _tag('3.0.0-rc.3'),
        _tag('2.01.0'),
        _tag('4.0.0/path'),
        _tag('5.0.0')..['draft'] = true,
        _tag('6.0.0')..['prerelease'] = true,
      ]);
      expect(list.map((r) => r.version), ['1.10.0', '1.9.9']);
      expect(list.last.bytes, 0);
      expect(list.first.bytes, standardEdition ? 3 : 5);
      expect(list.first.newerThan('1.9.9+900'), isTrue);
      expect(list.first.newerThan('1.10.0-rc.3+901'), isTrue);
      expect(list.first.newerThan('1.10.0+902'), isFalse);
      expect(list.first.newerThan('2.0.0+1'), isFalse);
      expect(() => list.first.newerThan('unknown'), throwsFormatException);
      expect(() => AppRelease.parse([]), throwsFormatException);
    },
  );

  test(
    'one public metadata request provides bounded notes without opening links',
    () async {
      var requests = 0;
      final client = GitHubReleases(
        client: MockClient((request) async {
          requests++;
          expect(request.url.host, 'api.github.com');
          expect(request.url.path, '/repos/boommasterxd/transcriber/releases');
          expect(request.followRedirects, isFalse);
          expect(request.headers.containsKey('authorization'), isFalse);
          final tags = [
            _tag('1.2.3')
              ..['body'] =
                  '## Changes\n* \u202eDetails [here](https://other.invalid)',
            _tag('1.2.2')..['body'] = 'X' * 9000,
            _tag('1.2.1'),
          ];
          return http.Response.bytes(utf8.encode(jsonEncode(tags)), 200);
        }),
      );
      addTearDown(client.close);
      final list = await client.list();
      expect(
        list.first.notes,
        '## Changes\n* Details [here](https://other.invalid)',
      );
      expect(
        list.first.page.toString(),
        'https://github.com/boommasterxd/transcriber/releases/tag/v1.2.3',
      );
      expect(list[1].notes.length, 8192);
      expect(list.last.notes, isEmpty);
      expect(requests, 1);
    },
  );

  test('never follows a metadata redirect to a different host', () async {
    final client = GitHubReleases(
      client: MockClient((request) async {
        expect(request.followRedirects, isFalse);
        return http.Response(
          '',
          302,
          headers: {'location': 'https://other.invalid'},
        );
      }),
    );
    addTearDown(client.close);
    await expectLater(client.list(), throwsA(UpdateFailure.network));
  });
}

void _desktopAssets() {
  final tag = _tag('1.2.3');
  final assets = tag['assets']! as List;
  const names = {
    ReleasePackage.deb: 'linux-x86_64.deb',
    ReleasePackage.rpm: 'linux-x86_64.rpm',
    ReleasePackage.appImage: 'linux-x86_64.AppImage',
    ReleasePackage.windows: 'windows-x64.exe',
  };
  Uri? download(ReleasePackage format) =>
      AppRelease.parse([tag], package: format).single.desktopDownload;
  for (final suffix in names.values) {
    assets.add({
      'name': 'transcriber-1.2.3-$suffix',
      'size': 20,
      'state': 'uploaded',
      'digest': 'sha256:$_hash',
      'browser_download_url': 'https://example.invalid/',
    });
  }
  for (final format in names.keys) {
    expect(download(format), isNull);
  }
  for (final os in ['linux', 'windows']) {
    assets.add({'name': 'SHA256SUMS-$os', 'state': 'uploaded'});
  }
  for (final entry in names.entries) {
    expect(
      download(entry.key).toString(),
      'https://github.com/boommasterxd/transcriber/releases/download/v1.2.3/transcriber-1.2.3-${entry.value}',
    );
  }
  expect(download(ReleasePackage.unknown), isNull);
  assets.add(assets.last);
  expect(download(ReleasePackage.windows), isNull);
  expect(download(ReleasePackage.deb), isNotNull);
}
