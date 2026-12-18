import 'dart:io';

import 'package:path/path.dart' as p;

import '../../core/platform.dart';
import '../../data/models/app_release.dart';

/// The build stamps each package next to the executable, independent of the
/// host distribution, launch symlink and any other installed package managers.
Future<ReleasePackage> installedPackage() async {
  if (!isDesktop) return ReleasePackage.android;
  if (Platform.isWindows) return ReleasePackage.windows;
  final directory = p.dirname(Platform.resolvedExecutable);
  final marker = File(p.join(directory, 'package-format'));
  try {
    if (await FileSystemEntity.type(marker.path, followLinks: false) ==
            FileSystemEntityType.file &&
        await marker.length() <= 16) {
      return switch ((await marker.readAsString()).trim()) {
        'deb' => ReleasePackage.deb,
        'rpm' => ReleasePackage.rpm,
        'AppImage' => ReleasePackage.appImage,
        _ => ReleasePackage.unknown,
      };
    }
  } on IOException {
    return ReleasePackage.unknown;
  } on FormatException {
    return ReleasePackage.unknown;
  }
  // Old AppImages have no marker. Ignore inherited APPIMAGE on other builds.
  final mount = Platform.environment['APPDIR'];
  if (mount != null &&
      p.isAbsolute(mount) &&
      p.equals(directory, p.join(mount, 'usr/lib/transcriber')) &&
      Platform.environment['APPIMAGE']?.isNotEmpty == true) {
    return ReleasePackage.appImage;
  }
  return ReleasePackage.unknown;
}
