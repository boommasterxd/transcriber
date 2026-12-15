import 'selection_graph.dart';

const knownAssetOwners = <String, String>{
  'docs/privacy-policy.md': 'lib/ui/widgets/privacy_policy_sheet.dart',
  'docs/privacy-policy-en.md': 'lib/ui/widgets/privacy_policy_sheet.dart',
  'assets/images/launcher/blue.png': 'lib/ui/widgets/buttons.dart',
  'assets/images/launcher/violet.png': 'lib/ui/widgets/buttons.dart',
  'assets/images/launcher/emerald.png': 'lib/ui/widgets/buttons.dart',
  'assets/images/launcher/amber.png': 'lib/ui/widgets/buttons.dart',
  'assets/images/launcher/magenta.png': 'lib/ui/widgets/buttons.dart',
  'assets/images/launcher/wine.png': 'lib/ui/widgets/buttons.dart',
  'assets/images/providers/openai.png': 'lib/ui/widgets/provider_logo.dart',
  'assets/images/providers/openai_dark.png':
      'lib/ui/widgets/provider_logo.dart',
  'assets/images/providers/gemini.png': 'lib/ui/widgets/provider_logo.dart',
};

bool addAssetDependencies(
  ImportGraph graph,
  ImportGraph execution,
  List<String> changed,
  Set<String> checkoutPaths,
) {
  for (final asset in changed.where(knownAssetOwners.containsKey)) {
    final owner = knownAssetOwners[asset]!;
    if (!execution.containsKey(owner) || !checkoutPaths.contains(asset)) {
      return false;
    }
    graph[owner]!.add(asset);
  }
  return true;
}
