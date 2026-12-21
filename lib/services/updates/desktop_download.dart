import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../data/models/app_release.dart';
import 'appimage_delta.dart';
import 'github_releases.dart';

Future<Directory> _cache() async {
  final base = await getApplicationCacheDirectory();
  final root = Directory(p.join(base.path, 'desktop-updates'));
  await root.create(recursive: true);
  if (await FileSystemEntity.type(root.path, followLinks: false) !=
      FileSystemEntityType.directory) {
    throw UpdateFailure.storage;
  }
  return root;
}

Future<void> cleanUpdateCache() async {
  try {
    final root = await _cache();
    await for (final folder in root.list(followLinks: false)) {
      if (folder is! Directory ||
          !RegExp(r'^fetch-[A-Za-z0-9]+$').hasMatch(p.basename(folder.path))) {
        continue;
      }
      await _cleanFolder(folder);
    }
  } on Exception {
    // An installer can still own the file. Try again on the next launch.
  }
}

Future<void> _cleanFolder(Directory folder) async {
  await for (final file in folder.list(followLinks: false)) {
    if (file is File &&
        RegExp(
          r'^transcriber-\d+\.\d+\.\d+-(windows-x64\.exe|linux-x86_64\.(deb|rpm|AppImage))$',
        ).hasMatch(p.basename(file.path))) {
      await file.delete();
    }
  }
  if (await folder.list().isEmpty) await folder.delete();
}

Future<String> sha256File(File file) => Isolate.run(
  () async => (await sha256.bind(file.openRead()).first).toString(),
);

Future<void> verifyPackage(File file, AppRelease release) async {
  if (await FileSystemEntity.type(file.path, followLinks: false) !=
          FileSystemEntityType.file ||
      await file.length() != release.bytes ||
      await sha256File(file) != release.digest) {
    throw UpdateFailure.invalid;
  }
}

class DesktopDownload {
  DesktopDownload(this.release, this.progress, {http.Client? client})
    : _client = client ?? http.Client();
  final AppRelease release;
  final void Function(int) progress;
  final http.Client _client;
  final _comparison = ImageComparison();
  bool _cancelled = false;
  int _last = -1;
  void cancel() {
    _cancelled = true;
    _comparison.cancel();
    _client.close();
  }

  Future<File> fetch({File? image, Directory? cache}) async {
    final uri = release.desktopDownload;
    if (uri == null || release.digest == null) throw UpdateFailure.invalid;
    final limit = Timer(const Duration(minutes: 10), _client.close);
    File? output;
    try {
      final sums = await _small(uri.resolve(release.package.checksum), 4096);
      final name = uri.pathSegments.last;
      final lines = const LineSplitter().convert(ascii.decode(sums));
      if (lines.where((line) => line.endsWith(' *$name')).length != 1 ||
          !lines.contains('${release.digest} *$name')) {
        throw UpdateFailure.invalid;
      }
      final folder = await (cache ?? await _cache()).createTemp('fetch-');
      output = File(p.join(folder.path, name));
      if (image == null || !await _partial(uri, lines, image, output)) {
        if (_cancelled) throw UpdateFailure.cancelled;
        await _write(uri, output, null, const []);
        await verifyPackage(output, release);
      }
      if (_cancelled) throw UpdateFailure.cancelled;
      return output;
    } on Object {
      if (output != null) {
        try {
          if (await output.exists()) await output.delete();
          await output.parent.delete();
        } on IOException {
          /* Retry during startup. */
        }
      }
      if (_cancelled) throw UpdateFailure.cancelled;
      rethrow;
    } finally {
      limit.cancel();
      _client.close();
    }
  }

  Future<bool> _partial(
    Uri uri,
    List<String> lines,
    File image,
    File output,
  ) async {
    final name = '${uri.pathSegments.last}.blocks';
    if (!lines.any((line) => line.endsWith(' *$name'))) return false;
    try {
      final hashes = await _small(uri.resolve(name), 65536);
      if (!lines.contains('${sha256.convert(hashes)} *$name')) return false;
      final ranges = await _comparison.compare(image, hashes, release.bytes);
      if (_cancelled) throw UpdateFailure.cancelled;
      if (ranges.isEmpty) return false;
      await _write(uri, output, image, ranges);
      await verifyPackage(output, release);
      return true;
    } on Exception {
      return false;
    } on UpdateFailure {
      if (_cancelled) rethrow;
      return false;
    }
  }

  Future<void> _write(
    Uri uri,
    File output,
    File? image,
    List<ImageRange> ranges,
  ) async {
    final sink = await output.open(mode: FileMode.write);
    try {
      if (ranges.isEmpty) {
        await _copy(await _get(uri), sink, 0, release.bytes);
      } else {
        for (final range in ranges) {
          final source = range.source == null
              ? await _get(uri, range)
              : image!.openRead(range.start, range.end);
          await _copy(source, sink, range.start, range.end);
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
  }

  Future<void> _copy(
    Stream<List<int>> data,
    RandomAccessFile file,
    int offset,
    int end,
  ) async {
    var written = offset;
    await for (final chunk in data.timeout(const Duration(seconds: 30))) {
      if (_cancelled) throw UpdateFailure.cancelled;
      written += chunk.length;
      if (written > end) throw UpdateFailure.invalid;
      await file.writeFrom(chunk);
      final percent = written * 100 ~/ release.bytes;
      if (_last != percent) {
        _last = percent;
        progress(percent);
      }
    }
    if (written != end) throw UpdateFailure.invalid;
  }

  Future<Uint8List> _small(Uri uri, int limit) async {
    final data = BytesBuilder(copy: false);
    await for (final chunk in (await _get(
      uri,
    )).timeout(const Duration(seconds: 20))) {
      if (data.length + chunk.length > limit) throw UpdateFailure.invalid;
      data.add(chunk);
    }
    return data.takeBytes();
  }

  Future<Stream<List<int>>> _get(Uri uri, [ImageRange? range]) async {
    var next = uri;
    for (var i = 0; i < 4; i++) {
      if (_cancelled) throw UpdateFailure.cancelled;
      if (next.scheme != 'https' ||
          next.port != 443 ||
          next.userInfo.isNotEmpty ||
          !const {
            'github.com',
            'release-assets.githubusercontent.com',
            'objects.githubusercontent.com',
          }.contains(next.host)) {
        throw UpdateFailure.invalid;
      }
      final request = http.Request('GET', next)..followRedirects = false;
      request.headers['Accept-Encoding'] = 'identity';
      if (range != null) {
        request.headers['Range'] = 'bytes=${range.start}-${range.end - 1}';
      }
      final response = await _client
          .send(request)
          .timeout(const Duration(seconds: 25));
      if (range == null && response.statusCode == 200) return response.stream;
      if (range != null &&
          response.statusCode == 206 &&
          response.headers['content-range'] ==
              'bytes ${range.start}-${range.end - 1}/${release.bytes}') {
        return response.stream;
      }
      await response.stream.listen(null).cancel();
      final location = response.headers['location'];
      if (location == null ||
          !const {301, 302, 303, 307, 308}.contains(response.statusCode)) {
        throw UpdateFailure.network;
      }
      next = next.resolve(location);
    }
    throw UpdateFailure.invalid;
  }
}
