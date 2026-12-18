import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../data/models/app_accent.dart';

/// Publish by rename in the same directory. Never follow a launcher symlink
/// or overwrite an entry that changed since it was inspected.
Future<void> publishLauncherFile(
  File target,
  List<int> bytes, {
  String? previous,
  bool createOnly = false,
}) async {
  await target.parent.create(recursive: true);
  final staging = await target.parent.createTemp('transcriber-');
  final file = File(p.join(staging.path, 'entry'));
  try {
    await file.writeAsBytes(bytes, flush: true);
    final kind = await FileSystemEntity.type(target.path, followLinks: false);
    if (kind != FileSystemEntityType.notFound &&
            (createOnly || kind != FileSystemEntityType.file) ||
        previous != null &&
            (kind != FileSystemEntityType.file ||
                await target.readAsString() != previous)) {
      throw const FileSystemException('Launcher changed');
    }
    await file.rename(target.path);
  } finally {
    if (await file.exists()) await file.delete();
    await staging.delete();
  }
}

final class LinuxLauncherIcon {
  const LinuxLauncherIcon(this.dataHome, this.executable);
  final String dataHome;
  final String executable;
  static const id = 'com.transcriber.app';
  static String? get userData {
    final env = Platform.environment;
    final path = env['XDG_DATA_HOME'];
    if (path != null && p.isAbsolute(path)) return path;
    final home = env['HOME'];
    return home == null || !p.isAbsolute(home)
        ? null
        : p.join(home, '.local', 'share');
  }

  File _asset(AppAccent accent) => File(
    p.join(
      p.dirname(executable),
      'data',
      'flutter_assets',
      'assets',
      'images',
      'launcher',
      '${accent.id}.png',
    ),
  );
  File persistent(AppAccent accent) =>
      File(p.join(dataHome, id, 'launcher-${accent.id}.png'));
  Future<void> cache(AppAccent accent) async {
    final target = persistent(accent);
    final bytes = await _asset(accent).readAsBytes();
    if (await FileSystemEntity.type(target.path, followLinks: false) ==
            FileSystemEntityType.file &&
        await target.length() == bytes.length &&
        listEquals(bytes, await target.readAsBytes())) {
      return;
    }
    await publishLauncherFile(target, bytes);
  }

  // The package owns /usr. A user override with the same desktop ID wins
  // without a second menu item. TryExec hides it after uninstallation.
  Future<bool> package(AppAccent accent) async {
    final usr = p.dirname(p.dirname(p.dirname(executable)));
    if (executable != p.join(usr, 'lib', 'transcriber', 'transcriber')) {
      return false;
    }
    final system = File(p.join(usr, 'share', 'applications', '$id.desktop'));
    if (!await system.exists()) return false;
    final entry = File(p.join(dataHome, 'applications', '$id.desktop'));
    final template = await system.readAsString();
    if (!template.contains('\nIcon=$id\n') ||
        !template.contains('\nExec=transcriber %f\n')) {
      return false;
    }
    String render(AppAccent choice) => template.replaceFirst(
      '\nIcon=$id\n',
      '\nX-Transcriber-Accent=true\nTryExec=$executable\nIcon=${_asset(choice).path}\n',
    );
    final kind = await FileSystemEntity.type(entry.path, followLinks: false);
    String? previous;
    if (kind != FileSystemEntityType.notFound) {
      if (kind != FileSystemEntityType.file || await entry.length() > 16384) {
        return false;
      }
      previous = await entry.readAsString();
      if (!AppAccent.values.any((choice) => previous == render(choice))) {
        return false;
      }
    }
    if (accent == AppAccent.blue) {
      if (previous != null && await entry.readAsString() == previous) {
        await entry.delete();
        return true;
      }
      return false;
    }
    final next = render(accent);
    if (previous != next) {
      await publishLauncherFile(
        entry,
        utf8.encode(next),
        previous: previous,
        createOnly: previous == null,
      );
      return true;
    }
    return false;
  }

  // Gear Lever owns the launch command. Change only the main group's Icon
  // and preserve comments, localized keys, actions and line endings.
  Future<bool> external(
    AppAccent accent,
    Future<String> Function() match,
  ) async {
    final name = await match();
    if (name.isEmpty ||
        p.basename(name) != name ||
        !name.endsWith('.desktop')) {
      return false;
    }
    final entry = File(p.join(dataHome, 'applications', name));
    if (await FileSystemEntity.type(entry.path, followLinks: false) !=
            FileSystemEntityType.file ||
        await entry.length() > 16384) {
      return false;
    }
    final previous = await entry.readAsString();
    final group = RegExp(
      r'^\[Desktop Entry\]\r?$',
      multiLine: true,
    ).firstMatch(previous);
    if (group == null) return false;
    final end = previous.indexOf('\n[', group.end);
    final body = previous.substring(group.end, end < 0 ? null : end);
    final icons = RegExp(
      r'^Icon[ \t]*=[^\r\n]*',
      multiLine: true,
    ).allMatches(body);
    if (icons.length != 1) return false;
    final icon = icons.single;
    final path = persistent(accent).path;
    if (path.contains(RegExp(r'[\r\n\\]'))) {
      throw const FormatException('Unsupported icon path');
    }
    if (accent == AppAccent.blue &&
        !AppAccent.values.any(
          (a) => icon.group(0) == 'Icon=${persistent(a).path}',
        )) {
      return false;
    }
    await cache(accent);
    final next = previous.replaceRange(
      group.end + icon.start,
      group.end + icon.end,
      'Icon=$path',
    );
    if (previous != next && await match() == name) {
      await publishLauncherFile(entry, utf8.encode(next), previous: previous);
      return true;
    }
    return false;
  }
}
