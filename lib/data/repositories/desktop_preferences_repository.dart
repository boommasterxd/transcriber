import 'package:shared_preferences/shared_preferences.dart';

import 'read_preferences.dart';

import '../models/desktop_preferences.dart';

/// No transcripts, audio, editor identifiers or clipboard content are stored.
final class DesktopPreferencesRepository {
  static const _key = 'desktop.actions.v1';

  Future<DesktopPreferences> load({bool setup = false}) async {
    final prefs = await readPreferences();
    if (prefs == null) return const DesktopPreferences(clipboard: false);
    if (setup && !prefs.containsKey(_key)) return DesktopPreferences.fresh;
    return DesktopPreferences.fromList(prefs.getStringList(_key));
  }

  Future<void> save(DesktopPreferences next) async {
    final prefs = await SharedPreferences.getInstance();
    try {
      if (!await prefs.setStringList(_key, next.toList())) {
        throw StateError('Could not save desktop preferences');
      }
    } on Object {
      await prefs.reload();
      rethrow;
    }
  }
}
