import 'dart:io';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:path/path.dart' as p;

import '../desktop/desktop_host.dart';

Future<String?> _destination(String fileType, String title) async {
  if (Platform.isLinux) {
    // GTK 3 requires explicit overwrite confirmation, which the Linux
    // file selector plugin does not request.
    return DesktopHost.channel.invokeMethod<String>('exportLocation', {
      'title': title,
      'type': fileType,
    });
  }
  final location = await FileSelectorPlatform.instance.getSaveLocation(
    acceptedTypeGroups: [
      XTypeGroup(label: fileType, extensions: const ['txt']),
    ],
    options: const SaveDialogOptions(suggestedName: 'Transcriber.txt'),
  );
  return location?.path;
}

/// Never derive paths from note text or truncate an existing export on error.
Future<void> saveDesktopNote(String text, String fileType, String title) async {
  final path = await _destination(fileType, title);
  if (path == null) return;
  final type = await FileSystemEntity.type(path, followLinks: false);
  if (!p.isAbsolute(path) ||
      type != FileSystemEntityType.file &&
          type != FileSystemEntityType.notFound) {
    throw const FileSystemException('Invalid export path');
  }
  final staging = await File(path).parent.createTemp('.transcriber-export-');
  final output = File(p.join(staging.path, 'note.txt'));
  try {
    await output.writeAsString(text, flush: true);
    await output.rename(path);
  } finally {
    if (await output.exists()) await output.delete();
    await staging.delete();
  }
}
