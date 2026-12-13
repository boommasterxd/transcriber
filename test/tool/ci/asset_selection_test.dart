import 'package:flutter_test/flutter_test.dart';

import 'git_fixture.dart';

void main() {
  const cases = {
    'assets/images/launcher/blue.png': 'buttons',
    'assets/images/providers/openai.png': 'provider_logo',
    'docs/privacy-policy.md': 'privacy_policy_sheet',
    'docs/privacy-policy-en.md': 'privacy_policy_sheet',
  };
  for (final entry in cases.entries) {
    final asset = entry.key;
    test('selects consumers of $asset and falls back on removal', () async {
      final fixture = await GitFixture.create();
      addTearDown(fixture.dispose);
      final source = 'lib/ui/widgets/${entry.value}.dart';
      await fixture.write({
        asset: 'synthetic asset',
        source: fixtureSource('consumer', 1),
        'test/consumer_test.dart': "import '../$source';\n",
      });
      fixture.base = await fixture.commit();

      final edit = await fixture.plan({asset: 'changed synthetic asset'});
      expect(edit['mode'], 'selected');
      expect(edit['tests'], ['test/consumer_test.dart']);

      fixture.base = edit['head']! as String;
      await fixture.remove(asset);
      expect((await fixture.plan({}))['mode'], 'full');
    });
  }
}
