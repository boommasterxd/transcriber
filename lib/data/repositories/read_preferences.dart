import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

/// Desktop stores peripheral preferences in a separate JSON file. Never mark
/// an unreadable legacy source as imported or replace it with an empty file.
/// Writes deliberately use the plugin directly so failures remain visible.
Future<SharedPreferences?> readPreferences() async {
  try {
    return await SharedPreferences.getInstance();
  } on FormatException {
    if (!Platform.isLinux && !Platform.isWindows) rethrow;
    return null;
  }
}
