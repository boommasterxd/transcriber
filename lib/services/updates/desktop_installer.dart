import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../data/models/app_release.dart';
import '../desktop/desktop_host.dart';
import 'desktop_download.dart';
import 'github_releases.dart';
import 'installed_package.dart';

const imageInfo =
    'gh-releases-zsync|boommasterxd|transcriber|latest|transcriber-*-linux-x86_64.AppImage.zsync';

/// A renamed AppImage is valid. An extracted directory or a launcher pointing
/// at some other file must never authorize replacing an arbitrary pathname.
Future<File?> currentAppImage() async {
  final image = Platform.environment['APPIMAGE'];
  final mount = Platform.environment['APPDIR'];
  if (!Platform.isLinux ||
      image == null ||
      mount == null ||
      !p.isAbsolute(image) ||
      !p.equals(
        Platform.resolvedExecutable,
        p.join(mount, 'usr/lib/transcriber/transcriber'),
      )) {
    return null;
  }
  final file = File(image);
  if (await FileSystemEntity.type(image, followLinks: false) !=
      FileSystemEntityType.file) {
    return null;
  }
  // The pinned type-2 runtime carries the application's identity in .upd_info.
  final header = await file.open();
  try {
    final bytes = await header.read(1024 * 1024);
    if (bytes.length < 11 ||
        bytes[8] != 65 ||
        bytes[9] != 73 ||
        bytes[10] != 2 ||
        !latin1.decode(bytes).contains('$imageInfo\x00')) {
      return null;
    }
    return file;
  } finally {
    await header.close();
  }
}

Future<void> installDesktop(
  File package,
  AppRelease release,
  String? originalDigest,
) async {
  if (await installedPackage() != release.package ||
      p.basename(package.path) != release.desktopDownload?.pathSegments.last) {
    throw UpdateFailure.invalid;
  }
  await verifyPackage(package, release);
  switch (release.package) {
    case ReleasePackage.windows:
      await DesktopHost.channel.invokeMethod<void>(
        'installUpdate',
        package.path,
      );
    case ReleasePackage.appImage:
      final image = await currentAppImage();
      if (image == null || originalDigest == null) throw UpdateFailure.install;
      await replaceAppImage(image, package, release, originalDigest);
    case ReleasePackage.rpm || ReleasePackage.deb:
      // PackageKit asks the desktop's authentication agent for authorization.
      // Do not invoke a shell or collect a password.
      final legacy = await File('/usr/bin/pkcon').exists();
      final child = await Process.start(
        legacy ? '/usr/bin/pkcon' : '/usr/bin/pkgcli',
        legacy
            ? ['--noninteractive', 'install-local', package.absolute.path]
            : ['--yes', 'install', package.absolute.path],
        environment: {'LC_ALL': 'C'},
      );
      final result = child.exitCode.timeout(
        const Duration(minutes: 10),
        onTimeout: () {
          child.kill();
          throw UpdateFailure.install;
        },
      );
      await Future.wait<void>([
        child.stdout.drain<void>(),
        child.stderr.drain<void>(),
        result.then((status) {
          if (status != 0) throw UpdateFailure.install;
        }),
      ], eagerError: true);
    default:
      throw UpdateFailure.invalid;
  }
}

/// Stage on the destination filesystem. A failed verification, permission
/// error or concurrent Gear Lever update leaves the original path untouched.
Future<void> replaceAppImage(
  File image,
  File package,
  AppRelease release,
  String previous,
) async {
  final original = await image.stat();
  if (original.type != FileSystemEntityType.file ||
      (original.mode & 0x40) == 0) {
    throw UpdateFailure.install;
  }
  if (previous != await sha256File(image)) throw UpdateFailure.invalid;
  final folder = await image.parent.createTemp('.transcriber-update-');
  final staged = File(p.join(folder.path, 'Transcriber.AppImage'));
  try {
    await package.copy(staged.path);
    await verifyPackage(staged, release);
    final mode = (original.mode & 0x1ff).toRadixString(8);
    final change = await Process.run('/usr/bin/chmod', [
      mode,
      '--',
      staged.path,
    ]);
    if (change.exitCode != 0 ||
        await FileSystemEntity.type(image.path, followLinks: false) !=
            FileSystemEntityType.file ||
        previous != await sha256File(image)) {
      throw UpdateFailure.install;
    }
    await staged.rename(image.path);
  } finally {
    try {
      if (await staged.exists()) await staged.delete();
      await folder.delete();
    } on IOException {
      /* The package has already been handed off. */
    }
  }
}
