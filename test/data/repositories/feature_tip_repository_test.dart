import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transcriber/data/models/feature_tips.dart';
import 'package:transcriber/data/repositories/feature_tip_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final repository = FeatureTipRepository();

  test('restores tip opt-outs and display history', () async {
    SharedPreferences.setMockInitialValues({});
    final shown = DateTime.utc(2026, 12, 1, 8);
    await repository.save(
      FeatureTips(
        enabled: false,
        hidden: const {FeatureTip.keyboard},
        last: FeatureTip.pill,
        shownAt: shown,
      ),
    );

    await (await SharedPreferences.getInstance()).reload();
    final restored = await repository.load();
    expect(restored.enabled, isFalse);
    expect(restored.hidden, {FeatureTip.keyboard});
    expect(restored.last, FeatureTip.pill);
    expect(restored.shownAt, shown);
  });
}
