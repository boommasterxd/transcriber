import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transcriber/data/models/feature_tips.dart';
import 'package:transcriber/data/repositories/feature_tip_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final repository = FeatureTipRepository();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('persists individual and global opt-outs independently', () async {
    final initial = await repository.load();
    await repository.save(initial.toggle(false, FeatureTip.keyboard));
    final hidden = await repository.load();
    await repository.save(hidden.toggle(false));

    await (await SharedPreferences.getInstance()).reload();
    final disabled = await repository.load();
    expect(disabled.enabled, isFalse);
    final enabled = disabled.toggle(true);
    expect(enabled.enabled, isTrue);
    expect(enabled.next({FeatureTip.keyboard}), isNull);
    expect(enabled.next({FeatureTip.pill}), FeatureTip.pill);
  });

  test(
    'restores the seven-day interval and rotates to an eligible tip',
    () async {
      final shown = DateTime.utc(2026, 12, 1, 8);
      await repository.save(
        const FeatureTips().shown(FeatureTip.keyboard, shown),
      );
      await (await SharedPreferences.getInstance()).reload();
      final restored = await repository.load();

      expect(
        restored.due(shown.add(const Duration(days: 6, hours: 23))),
        isFalse,
      );
      expect(restored.due(shown.add(const Duration(days: 7))), isTrue);
      expect(
        restored.next({FeatureTip.pill, FeatureTip.dictionary}),
        FeatureTip.dictionary,
      );
    },
  );
}
