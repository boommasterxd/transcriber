import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../data/models/app_accent.dart';
import 'desktop_host.dart';
import 'linux_launcher_icon.dart';

typedef LauncherStatus = ({bool enabled, bool externalMenu, bool moved});

/// The shell and portal cannot see a desktop file inside a temporary mount.
/// Only an explicit user action can create or remove a per-user entry.
final class AppImageLauncher {
  AppImageLauncher._(this._image, this._usr, String dataHome)
    : _entry = File(p.join(dataHome, 'applications', '$_id.desktop')),
      _icon = File(p.join(dataHome, _id, 'appimage.png'));

  static const _id = LinuxLauncherIcon.id;
  AppAccent? _accent;
  LinuxLauncherIcon get _icons =>
      LinuxLauncherIcon(_icon.parent.parent.path, Platform.resolvedExecutable);
  static const _marker = 'X-Transcriber-AppImage=true';
  static final current = _detect();
  final String _image;
  final String _usr;
  final File _entry;
  final File _icon;
  Future<LauncherStatus?>? _pending;

  // Keep the downloaded filename out of Exec. GIO checks the literal path
  // before expanding %% and rejects otherwise valid paths containing '%'.
  Link get _link => Link(p.join(_icon.parent.path, 'Transcriber.AppImage'));

  static AppImageLauncher? _detect() {
    if (!Platform.isLinux) return null;
    final env = Platform.environment;
    final image = env['APPIMAGE'];
    final mount = env['APPDIR'];
    final root = LinuxLauncherIcon.userData;
    if (image == null || mount == null || root == null) return null;
    if (![image, mount, root].every(p.isAbsolute)) return null;
    final usr = p.join(mount, 'usr');
    if (Platform.resolvedExecutable !=
        p.join(usr, 'lib', 'transcriber', 'transcriber')) {
      return null;
    }
    return AppImageLauncher._(image, usr, root);
  }

  Future<void> reconcile() async {
    if (await _entry.exists()) await installed();
  }

  // Share an in-flight startup check with setup or settings, then drop it.
  Future<LauncherStatus?> installed() =>
      _pending ??= _inspect().whenComplete(() => _pending = null);

  /// A package-owned or edited entry is outside our control. An exact match
  /// can change visibility, but never its target, without a new opt-in.
  Future<LauncherStatus?> _inspect() async {
    final kind = await FileSystemEntity.type(_entry.path, followLinks: false);
    if (kind == FileSystemEntityType.notFound) {
      for (final root in const ['/usr/share', '/usr/local/share']) {
        if (await File(p.join(root, 'applications', '$_id.desktop')).exists()) {
          return null;
        }
      }
      return (
        enabled: false,
        externalMenu: await _externalMenu(),
        moved: false,
      );
    }
    if (kind != FileSystemEntityType.file || await _entry.length() > 16384) {
      return null;
    }
    final previous = await _entry.readAsString();
    if (!previous.contains(_marker)) return null;
    final hidden = previous.contains('\nNoDisplay=true\n');
    final template = await _template();
    final current = AppAccent.values
        .where(
          (color) =>
              previous == _render(template, hidden: hidden, accent: color),
        )
        .firstOrNull;
    if (current == null) return null;
    final moved = !await _sameImage();
    final external = await _externalMenu();
    final color = _accent ?? current;
    if (!moved && color != AppAccent.blue) await _icons.cache(color);
    if (!moved && (hidden != external || current != color)) {
      final body = _render(template, hidden: external, accent: color);
      await publishLauncherFile(_entry, utf8.encode(body), previous: previous);
      await _refresh();
    }
    return (enabled: true, externalMenu: external, moved: moved);
  }

  Future<String> _menuName() async =>
      await DesktopHost.channel.invokeMethod<String>('appImageMenu') ?? '';

  Future<bool> _externalMenu() async => (await _menuName()).isNotEmpty;

  Future<bool> setAccent(AppAccent accent) async {
    _accent = accent;
    await _pending;
    final updated = await _icons.external(accent, _menuName);
    if (!await _entry.exists()) return updated;
    final status = await installed();
    return updated ||
        status != null &&
            status.enabled &&
            !status.moved &&
            !status.externalMenu;
  }

  Future<bool> _sameImage() async {
    if (!await _link.exists()) return false;
    final target = await _link.target();
    if (target == _image) return true;
    if (!p.isAbsolute(target) || !await File(target).exists()) return false;
    return FileSystemEntity.identical(target, _image);
  }

  // Desktop Entry has two escaping layers, Exec quoting and key-file values.
  String get _command {
    if (RegExp(r'[=%\x00-\x1f]').hasMatch(_link.path)) {
      throw const FormatException('Unsupported AppImage path');
    }
    final arg = _link.path.replaceAllMapped(
      RegExp(r'["`$\\]'),
      (m) => '\\${m[0]}',
    );
    return 'Exec="${_key(arg)}" %f';
  }

  String _key(String value) => value
      .replaceAll('\\', '\\\\')
      .replaceAll('\t', r'\t')
      .replaceAll('\r', r'\r')
      .replaceAll('\n', r'\n');

  Future<void> setInstalled(bool enabled) async {
    final status = await installed();
    if (status == null) throw StateError('Launcher is externally managed');
    if (status.enabled == enabled && !(enabled && status.moved)) return;
    if (enabled) {
      await _create(hidden: status.externalMenu);
    } else {
      await _entry.delete();
      if (await _link.exists()) await _link.delete();
      if (await _icon.exists()) await _icon.delete();
    }
    await _refresh();
  }

  Future<String> _template() =>
      File(p.join(_usr, 'share', 'applications', '$_id.desktop'))
          .readAsString();

  String _render(
    String base, {
    required bool hidden,
    required AppAccent accent,
  }) {
    final icon = accent == AppAccent.blue ? _icon : _icons.persistent(accent);
    // The launcher copied by Gear Lever owns the window class. The canonical
    // ID already matches the GTK app and must not compete for the same window.
    final body = base
        .replaceFirst('StartupWMClass=$_id\n', '')
        .replaceFirst('Exec=transcriber %f', '$_marker\n$_command')
        .replaceFirst('Icon=$_id', 'Icon=${_key(icon.path)}');
    if (!body.contains(_marker)) {
      throw const FormatException('Invalid launcher');
    }
    if (!hidden) return body;
    // Keep the portal ID resolvable without advertising a second Open with
    // handler. Hidden=true would instead mask the entry completely.
    return body.replaceFirst(
      RegExp(r'^MimeType=.*$', multiLine: true),
      'NoDisplay=true',
    );
  }

  Future<void> _create({required bool hidden}) async {
    if (!await File(_image).exists()) {
      throw const FileSystemException('AppImage moved');
    }
    final share = p.join(_usr, 'share');
    final accent = _accent ?? AppAccent.blue;
    if (accent != AppAccent.blue) await _icons.cache(accent);
    final body = _render(await _template(), hidden: hidden, accent: accent);
    final png = await File(p.join(share, 'pixmaps', '$_id.png')).readAsBytes();
    await publishLauncherFile(_icon, png);
    if (await _link.exists()) {
      await _link.update(_image);
    } else {
      await _link.create(_image);
    }
    await publishLauncherFile(_entry, utf8.encode(body));
  }

  Future<void> _refresh() async {
    const update = '/usr/bin/update-desktop-database';
    if (!await File(update).exists()) return;
    try {
      final process = await Process.start(update, [_entry.parent.path]);
      await Future.wait([
        process.stdout.drain<void>(),
        process.stderr.drain<void>(),
        process.exitCode.timeout(
          const Duration(seconds: 5),
          onTimeout: () {
            process.kill();
            return -1;
          },
        ),
      ]);
    } on ProcessException {
      // Desktop environments can also discover entries at the next login.
    }
  }
}
