import 'package:shared_preferences/shared_preferences.dart';

class UpdatePreferences {
  static const _key = 'updates.check_on_launch';

  Future<bool> automatic({bool fallback = true}) async =>
      (await SharedPreferences.getInstance()).getBool(_key) ?? fallback;

  Future<void> setAutomatic(bool value) async {
    if (!await (await SharedPreferences.getInstance()).setBool(_key, value)) {
      throw StateError('Unable to persist update preference');
    }
  }
}
