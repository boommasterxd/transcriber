import 'package:shared_preferences/shared_preferences.dart';

import 'read_preferences.dart';

import '../models/feature_tips.dart';

class FeatureTipRepository {
  static const _key = 'home.feature_tips.v1';

  Future<FeatureTips> load() async {
    final preferences = await readPreferences();
    return FeatureTips.fromList(preferences?.getStringList(_key) ?? const []);
  }

  Future<void> save(FeatureTips tips) async {
    final preferences = await SharedPreferences.getInstance();
    try {
      if (!await preferences.setStringList(_key, tips.toList())) {
        throw StateError('Could not save tip preferences');
      }
    } catch (_) {
      await preferences.reload();
      rethrow;
    }
  }
}
