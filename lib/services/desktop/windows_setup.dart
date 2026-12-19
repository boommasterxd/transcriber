import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:path/path.dart' as path;

/// Milestones, not estimates of elapsed time or bytes written.
enum InstallPhase { checking, copying, registering, complete }

/// The NSIS parent owns installation, registration and launching the app.
/// Only the temporary UI exchanges files in its own extracted directory.
class WindowsSetup {
  WindowsSetup._(
    this._root,
    this.version,
    this.destination,
    this.existing,
    this.license,
  );

  final Directory _root;
  final String version;
  final String destination;
  final bool existing;
  final String license;

  static Future<WindowsSetup> load(List<String> arguments) async {
    final binary = File(Platform.resolvedExecutable);
    if (!Platform.isWindows ||
        path.basename(binary.path) != 'TranscriberSetup.exe' ||
        arguments.length != 3) {
      throw const FormatException();
    }
    final root = binary.parent;
    final license = await File(path.join(root.path, 'LICENSE.txt'))
        .readAsString();
    if (license.trim().isEmpty) throw const FormatException();
    return WindowsSetup._(
      root,
      arguments[0],
      arguments[1],
      arguments[2] == '1',
      license,
    );
  }

  Future<String?> browse(String current) async {
    final selected = await FileSelectorPlatform.instance
        .getDirectoryPathWithOptions(
          FileDialogOptions(initialDirectory: path.windows.dirname(current)),
        );
    if (selected == null) return null;
    return path.windows.basename(selected).toLowerCase() == 'transcriber'
        ? selected
        : path.windows.join(selected, 'Transcriber');
  }

  // Reserve room for the longest asset path and the uninstaller. Only accept
  // a local absolute folder. Never merge a fresh install into existing files.
  Future<bool> available(String folder) async {
    if (existing) return folder == destination;
    if (folder.length > 150 ||
        !RegExp(r'^[a-zA-Z]:\\').hasMatch(folder) ||
        RegExp(r'[\x00-\x1f<>:"/|?*]').hasMatch(folder.substring(2))) {
      return false;
    }
    for (final part in folder.substring(3).split('\\')) {
      if (part.isEmpty || part.endsWith('.') || part.endsWith(' ')) {
        return false;
      }
    }
    final type = await FileSystemEntity.type(folder, followLinks: false);
    return type == FileSystemEntityType.notFound ||
        (type == FileSystemEntityType.directory &&
            await Directory(folder).list(followLinks: false).isEmpty);
  }

  File _file(String name) => File(path.join(_root.path, name));

  Future<bool> install(
    String folder,
    bool shortcut, {
    required void Function(InstallPhase) onPhase,
  }) async {
    try {
      if (!await available(folder)) return false;
    } on FileSystemException {
      return false;
    }
    // Windows profile APIs expect a BOM for Unicode INI values. Publish the
    // complete request once, so a close during editing cannot start a copy.
    final request =
        '\ufeff[Setup]\r\nFolder=$folder\r\nDesktop=${shortcut ? 1 : 0}\r\n';
    final bytes = Uint16List.fromList(request.codeUnits).buffer.asUint8List();
    final pending = await _file('pending.ini').writeAsBytes(bytes, flush: true);
    await pending.rename(_file('install.ini').path);
    onPhase(InstallPhase.copying);
    final copied = _file('copied');
    var registering = false;
    final watch = Stopwatch()..start();
    while (watch.elapsed < const Duration(minutes: 5)) {
      if (await _file('installed').exists()) return true;
      if (await _file('failed').exists()) break;
      if (!registering && await copied.exists()) {
        registering = true;
        onPhase(InstallPhase.registering);
      }
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    throw const FileSystemException();
  }

  Future<void> requestLaunch() => _file('launch').create();
}
