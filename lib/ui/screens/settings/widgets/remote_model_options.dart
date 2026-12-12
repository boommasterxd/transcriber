import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../services/remote/remote_api_client.dart';
import '../../../widgets/motion.dart';
import 'remote_model_option.dart';

/// Scrollable, accessible choices from the provider's live task-specific catalog.
class RemoteModelOptions extends StatelessWidget {
  const RemoteModelOptions({
    super.key,
    required this.catalog,
    required this.selectedModelId,
    required this.onSelect,
    required this.onRefresh,
    required this.strings,
  });

  final AsyncValue<List<RemoteModelInfo>> catalog;
  final String? selectedModelId;
  final ValueChanged<String> onSelect;
  final VoidCallback onRefresh;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    if (catalog.isLoading) {
      return SliverToBoxAdapter(
        child: SizedBox(
          height: 216,
          child: Center(
            child: BusyDots(label: strings.modelsLoading, width: 36),
          ),
        ),
      );
    }
    if (catalog.hasError || catalog.requireValue.isEmpty) {
      return SliverToBoxAdapter(child: _recovery(context));
    }
    final models = catalog.requireValue;
    return SliverList.builder(
      itemCount: models.length,
      itemBuilder: (context, index) {
        final model = models[index];
        return RemoteModelOption(
          key: ValueKey(model.id),
          model: model,
          selected: model.id == selectedModelId,
          onActivate: () => onSelect(model.id),
        );
      },
    );
  }

  Widget _recovery(BuildContext context) {
    final failed = catalog.hasError;
    final palette = context.palette;
    return Container(
      constraints: const BoxConstraints(minHeight: 216),
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            failed ? Icons.cloud_off_rounded : Icons.search_off_rounded,
            size: 32,
            color: palette.muted,
          ),
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            container: true,
            child: Column(
              children: [
                Text(
                  failed ? strings.modelLoadFailed : strings.noModels,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (failed) ...[
                  const SizedBox(height: 6),
                  Text(
                    strings.modelLoadHelp,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: palette.muted, height: 1.4),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),
          FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
              foregroundColor: palette.accentDeep,
              backgroundColor: palette.accentSoft,
              minimumSize: const Size(48, 48),
            ),
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh_rounded, size: 19),
            label: Text(failed ? strings.retry : strings.refreshModels),
          ),
        ],
      ),
    );
  }
}
