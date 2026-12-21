import 'dart:io';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';

import 'desktop_host.dart';

Future<String?> openDesktopDocument(
  String label,
  List<String> extensions,
) async {
  if (Platform.isLinux) {
    return DesktopHost.channel.invokeMethod<String>('importLocation', {
      'title': label,
      'extensions': extensions,
    });
  }
  final file = await FileSelectorPlatform.instance.openFile(
    acceptedTypeGroups: [XTypeGroup(label: label, extensions: extensions)],
  );
  return file?.path;
}

Future<String?> saveDesktopDocument(
  String title,
  String fileType,
  String name,
  String extension,
) async {
  if (Platform.isLinux) {
    // GTK 3 requires explicit overwrite confirmation, which the Linux
    // file selector plugin does not request.
    return DesktopHost.channel.invokeMethod<String>('exportLocation', {
      'title': title,
      'type': fileType,
      'name': name,
      'extensions': [extension],
    });
  }
  final location = await FileSelectorPlatform.instance.getSaveLocation(
    acceptedTypeGroups: [
      XTypeGroup(label: fileType, extensions: [extension]),
    ],
    options: SaveDialogOptions(suggestedName: name),
  );
  return location?.path;
}
