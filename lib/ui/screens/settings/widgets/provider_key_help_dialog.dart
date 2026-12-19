import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_palette.dart';
import '../../../../data/catalog/remote_catalog.dart';
import '../../../../data/models/remote_provider.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/app_dialog.dart';
import '../../../widgets/provider_logo.dart';

class ProviderKeyHelpDialog extends ConsumerWidget {
  const ProviderKeyHelpDialog({super.key, required this.provider});

  final RemoteProviderId provider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(stringsProvider);
    final google = provider == RemoteProviderId.google;
    final steps = google ? t.keyHelpGoogleSteps : t.keyHelpOpenAiSteps;
    final note = Theme.of(context).textTheme.bodySmall;
    return AppDialog(
      title: t.keyHelpTitle(RemoteCatalog.provider(provider).name),
      symbol: ProviderLogo(provider: provider, size: 25),
      labels: (cancel: t.actionClose, confirm: t.openPage),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (index, step) in steps.indexed) _HelpStep(index + 1, step),
          Text(t.keyHint, style: note),
          if (google) ...[
            const SizedBox(height: 8),
            Text(t.geminiTerms, style: note),
          ],
          const SizedBox(height: 8),
          Text(t.keyHelpNote, style: note),
        ],
      ),
    );
  }
}

class _HelpStep extends StatelessWidget {
  const _HelpStep(this.number, this.step);

  final int number;
  final String step;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 30,
          child: Text(
            '$number.',
            style: TextStyle(
              color: context.palette.accentDeep,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Expanded(child: Text(step)),
      ],
    ),
  );
}
