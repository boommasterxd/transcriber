import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../state/dictation_display.dart';
import '../../../../state/remote_models_provider.dart';
import '../../../../services/remote/remote_api_client.dart';
import '../../../widgets/content_loading.dart';
import '../../../widgets/state_message.dart';
import 'remote_model_option.dart';

/// Scrollable, accessible choices from the provider's live task-specific catalog.
class RemoteModelOptions extends ConsumerWidget {
  const RemoteModelOptions({
    required this.catalog,
    required this.query,
    required this.selection,
    required this.onSelect,
    required this.strings,
    super.key,
  });

  final RemoteModelsQuery query;
  final AsyncValue<List<RemoteModelInfo>> catalog;
  final ({String? id, bool pill}) selection;
  final ValueChanged<String> onSelect;
  final AppStrings strings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final models = catalog.value;
    if (catalog.isLoading && (models == null || models.isEmpty)) {
      return SliverToBoxAdapter(
        child: SizedBox(
          height: 216,
          child: Center(
            child: ContentLoading(
              label: strings.modelsLoading,
              shape: LoadingShape.models,
            ),
          ),
        ),
      );
    }
    if (models == null || models.isEmpty) {
      return SliverToBoxAdapter(child: _recovery());
    }
    final resolve = query.forTranscription
        ? ref.watch(
            dictationDisplayProvider((
              provider: query.provider,
              pill: selection.pill,
            )),
          )
        : null;
    final indices = {
      for (final (index, model) in models.indexed) model.id: index,
    };
    return SliverList.builder(
      itemCount: models.length,
      findChildIndexCallback: (key) => indices[(key as ValueKey<String>).value],
      itemBuilder: (context, index) {
        final model = models[index];
        return RemoteModelOption(
          key: ValueKey(model.id),
          model: model,
          timing: resolve == null
              ? null
              : strings.dictationTiming(resolve(model.id).mode),
          selected: model.id == selection.id,
          onActivate: () => onSelect(model.id),
        );
      },
    );
  }

  Widget _recovery() {
    final failed = catalog.hasError;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 216),
      child: StateMessage(
        icon: failed ? AppIcons.cloudOff : AppIcons.searchX,
        title: failed ? strings.modelLoadFailed : strings.noModels,
        detail: failed ? strings.modelLoadHelp : null,
      ),
    );
  }
}
