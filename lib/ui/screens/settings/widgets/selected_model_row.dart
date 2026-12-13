import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../data/catalog/remote_catalog.dart';
import '../../../../services/remote/remote_api_client.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/motion.dart';
import '../../../widgets/provider_logo.dart';
import 'remote_stage.dart';

/// Shows a valid catalog name or an actionable status, never a fabricated choice.
class SelectedModelRow extends ConsumerWidget {
  const SelectedModelRow({
    super.key,
    required this.selection,
    required this.catalog,
    required this.onTap,
  });

  final RemoteModelSelection selection;
  final AsyncValue<List<RemoteModelInfo>>? catalog;
  final VoidCallback onTap;

  ({String title, String? issue}) _content(AppStrings strings) {
    if (catalog == null) {
      return (title: strings.chooseModel, issue: null);
    }
    if (catalog!.isLoading) return (title: strings.modelsLoading, issue: null);
    if (catalog!.hasError) {
      return (title: strings.modelLoadStatus, issue: null);
    }
    final models = catalog!.requireValue;
    for (final model in models) {
      if (model.id == selection.modelId) {
        return (title: model.display, issue: null);
      }
    }
    if (models.isEmpty) return (title: strings.noModels, issue: null);
    return (
      title: strings.chooseModel,
      issue: selection.modelId.isEmpty ? null : strings.modelUnavailable,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final content = _content(strings);
    final palette = context.palette;
    return InkWell(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: palette.line)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ProviderLogo(provider: selection.provider, size: 28),
                const SizedBox(width: 12),
                Expanded(child: _modelDetails(context, content.title)),
                const SizedBox(width: 12),
                if (catalog?.isLoading ?? false)
                  const BusyDots()
                else
                  Icon(Icons.chevron_right_rounded, color: palette.muted),
              ],
            ),
            if (content.issue != null) ...[
              const SizedBox(height: 8),
              Text(
                content.issue!,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: palette.muted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _modelDetails(BuildContext context, String title) {
    final provider = RemoteCatalog.provider(selection.provider).name;
    final failed = catalog?.hasError == true && !catalog!.isLoading;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          failed ? provider : title,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: context.palette.ink,
          ),
        ),
        const SizedBox(height: 4),
        if (failed)
          Row(
            children: [
              Icon(
                Icons.cloud_off_rounded,
                size: 15,
                color: context.palette.muted,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          )
        else
          Text(
            provider,
            style: TextStyle(fontSize: 13, color: context.palette.body),
          ),
      ],
    );
  }
}
