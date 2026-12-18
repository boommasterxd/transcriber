import '../../core/edition.dart';

enum ReleasePackage {
  android(
    'APK',
    standardEdition ? 'standard-android.apk' : 'android.apk',
    standardEdition ? 'SHA256SUMS-standard' : 'SHA256SUMS',
  ),
  deb('DEB', 'linux-x86_64.deb', 'SHA256SUMS-linux'),
  rpm('RPM', 'linux-x86_64.rpm', 'SHA256SUMS-linux'),
  appImage('AppImage', 'linux-x86_64.AppImage', 'SHA256SUMS-linux'),
  windows('EXE', 'windows-x64.exe', 'SHA256SUMS-windows'),
  unknown('', '', '');

  const ReleasePackage(this.label, this.suffix, this.checksum);
  final String label;
  final String suffix;
  final String checksum;
}

/// A stable GitHub tag. Version codes and signatures are checked by Android.
class AppRelease {
  const AppRelease({
    required this.version,
    required this.published,
    required this.bytes,
    this.digest,
    this.notes = '',
    this.package = ReleasePackage.android,
  });

  final ReleasePackage package;
  Uri? get desktopDownload =>
      bytes == 0 ||
          digest == null ||
          package == ReleasePackage.android ||
          package == ReleasePackage.unknown ||
          !_version.hasMatch(version)
      ? null
      : Uri.parse(
          '$repository/releases/download/v$version/transcriber-$version-${package.suffix}',
        );
  final String version;
  final DateTime published;
  final int bytes;
  final String? digest;
  final String notes;

  static const repository = 'https://github.com/boommasterxd/transcriber';
  static const maxBytes = 150 * 1024 * 1024;
  static final _version = RegExp(
    r'^(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})$',
  );
  static final _hash = RegExp(r'^sha256:[a-f0-9]{64}$');

  Uri get page => Uri.parse('$repository/releases/tag/v$version');

  bool matches(AppRelease other) =>
      version == other.version &&
      bytes == other.bytes &&
      (digest == null || digest == other.digest);

  static AppRelease fromTransfer(Map<Object?, Object?> data) {
    final version = data['version'];
    final size = data['bytes'];
    final hash = data['hash'];
    final timestamp = data['published'];
    if (version is! String ||
        !_version.hasMatch(version) ||
        size is! int ||
        size <= 0 ||
        size > maxBytes ||
        timestamp is! int ||
        timestamp <= 0 ||
        (hash != null &&
            (hash is! String || !_hash.hasMatch('sha256:$hash')))) {
      throw const FormatException();
    }
    return AppRelease(
      version: version,
      published: DateTime.fromMillisecondsSinceEpoch(timestamp, isUtc: true),
      bytes: size,
      digest: hash as String?,
      notes: _notes(data['notes']),
    );
  }

  bool newerThan(String installed) {
    final name = installed.split('+').first;
    final core = name.split('-').first;
    final order = _compare(version, core);
    return order > 0 || (order == 0 && name != core);
  }

  static int _compare(String a, String b) {
    final left = _version.firstMatch(a);
    final right = _version.firstMatch(b);
    if (left == null || right == null) throw const FormatException();
    for (var index = 1; index <= 3; index++) {
      final order = int.parse(left[index]!).compareTo(int.parse(right[index]!));
      if (order != 0) return order;
    }
    return 0;
  }

  static List<AppRelease> parse(
    Object? response, {
    ReleasePackage package = ReleasePackage.android,
  }) {
    if (response is! List) throw const FormatException();
    final versions = <String, AppRelease>{};
    for (final item in response.whereType<Map<String, dynamic>>()) {
      final tag = item['tag_name'];
      if (item['draft'] != false ||
          item['prerelease'] != false ||
          tag is! String ||
          !tag.startsWith('v')) {
        continue;
      }
      final version = tag.substring(1);
      if (!_version.hasMatch(version)) continue;
      final published = DateTime.tryParse(item['published_at'].toString());
      if (published == null) throw const FormatException();
      versions[version] = _fromAssets(version, published, item, package);
    }
    if (versions.isEmpty) throw const FormatException();
    return versions.values.toList()
      ..sort((a, b) => _compare(b.version, a.version));
  }

  static AppRelease _fromAssets(
    String version,
    DateTime date,
    Map<String, dynamic> item,
    ReleasePackage package,
  ) {
    final assets = item['assets'];
    final entries = assets is List
        ? assets
              .whereType<Map<String, dynamic>>()
              .where((a) => a['state'] == 'uploaded')
              .toList()
        : <Map<String, dynamic>>[];
    final suffix = package.suffix;
    final packages = entries.where(
      (a) => a['name'] == 'transcriber-$version-$suffix',
    );
    final sums = entries.where((a) => a['name'] == package.checksum);
    final asset = packages.length == 1 ? packages.single : null;
    final size = asset?['size'];
    final hash = asset?['digest'];
    final ready =
        package != ReleasePackage.unknown &&
        sums.length == 1 &&
        size is int &&
        size > 0 &&
        size <= maxBytes &&
        (hash == null || (hash is String && _hash.hasMatch(hash)));
    return AppRelease(
      version: version,
      published: date,
      package: package,
      bytes: ready ? size : 0,
      digest: ready && hash is String ? hash.substring(7) : null,
      notes: _notes(item['body']),
    );
  }

  static String _notes(Object? body) {
    if (body is! String) return '';
    final text = body
        .replaceAll(
          RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F\u202A-\u202E\u2066-\u2069]'),
          '',
        )
        .trim();
    if (text.length <= 8192) return text;
    final end = (text.codeUnitAt(8190) & 0xFC00) == 0xD800 ? 8190 : 8191;
    return '${text.substring(0, end).trimRight()}…';
  }
}
