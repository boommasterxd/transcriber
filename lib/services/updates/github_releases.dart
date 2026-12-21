import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../data/models/app_release.dart';

import 'installed_package.dart';

enum UpdateFailure {
  network,
  rateLimit,
  invalid,
  storage,
  downloads,
  install,
  cancelled,
  downloadBlocked,
}

/// Metadata only. APK downloads belong to the user-started Android service.
class GitHubReleases {
  GitHubReleases({http.Client? client}) : _client = client ?? http.Client();

  static final _index = Uri.https(
    'api.github.com',
    '/repos/boommasterxd/transcriber/releases',
    {'per_page': '30'},
  );
  final http.Client _client;
  bool _closed = false;

  void close() {
    if (_closed) return;
    _closed = true;
    _client.close();
  }

  Future<List<AppRelease>> list() async {
    final data = await _metadata().timeout(const Duration(seconds: 15));
    return compute(_parseReleases, (data, await installedPackage()));
  }

  Future<Uint8List> _metadata() async {
    final request = http.Request('GET', _index)
      ..followRedirects = false
      ..headers['User-Agent'] = 'Transcriber';
    final response = await _client.send(request);
    if (response.statusCode != 200) {
      await response.stream.listen(null).cancel();
      if (response.statusCode == 403 || response.statusCode == 429) {
        throw UpdateFailure.rateLimit;
      }
      throw UpdateFailure.network;
    }
    final data = BytesBuilder(copy: false);
    await for (final bytes in response.stream) {
      if (_closed) throw UpdateFailure.cancelled;
      if (data.length + bytes.length > 2 * 1024 * 1024) {
        throw UpdateFailure.invalid;
      }
      data.add(bytes);
    }
    return data.takeBytes();
  }
}

List<AppRelease> _parseReleases((Uint8List, ReleasePackage) input) =>
    AppRelease.parse(jsonDecode(utf8.decode(input.$1)), package: input.$2);
