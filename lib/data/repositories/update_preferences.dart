import 'package:shared_preferences/shared_preferences.dart';

class UpdatePreferences {
  static const _key = 'updates.check_on_launch';

  Future<bool> firstCheck() async =>
      !(await SharedPreferences.getInstance()).containsKey(_key);

  Future<bool> automatic() async =>
      (await SharedPreferences.getInstance()).getBool(_key) ?? true;

  Future<void> setAutomatic(bool value) async {
    if (!await (await SharedPreferences.getInstance()).setBool(_key, value)) {
      throw StateError('Unable to persist update preference');
    }
  }
}
