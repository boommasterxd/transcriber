import 'dart:io';

import '../../data/models/app_release.dart';
import 'desktop_download.dart';
import 'desktop_installer.dart';
import 'github_releases.dart';

/// Owns the downloaded file and its source fingerprint as one installation.
class DesktopUpdates {
  DesktopDownload? _task;
  ({File file, AppRelease release, String? originalDigest})? _ready;

  bool get ready => _ready != null;

  void cancel() => _task?.cancel();

  Future<void> download(AppRelease release, void Function(int) progress) async {
    _ready = null;
    final task = _task = DesktopDownload(release, progress);
    try {
      final portable = release.package == ReleasePackage.appImage;
      final image = portable ? await currentAppImage() : null;
      if (portable && image == null) throw UpdateFailure.install;
      final digest = image == null ? null : await sha256File(image);
      final file = await task.fetch(image: image);
      _ready = (file: file, release: release, originalDigest: digest);
    } on FileSystemException {
      throw UpdateFailure.storage;
    } finally {
      task.cancel();
      _task = null;
    }
  }

  Future<void> install(AppRelease expected) async {
    final package = _ready;
    if (package == null || !identical(package.release, expected)) {
      throw UpdateFailure.invalid;
    }
    await installDesktop(package.file, expected, package.originalDigest);
    _ready = null;
  }
}
