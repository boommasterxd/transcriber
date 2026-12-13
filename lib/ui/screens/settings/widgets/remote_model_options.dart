import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../data/catalog/dictation_mode.dart';
import '../../../../state/remote_models_provider.dart';
import '../../../../services/remote/remote_api_client.dart';
import '../../../widgets/content_loading.dart';
import '../../../widgets/state_message.dart';
import '../../../widgets/motion_transition.dart';
import 'remote_model_option.dart';

/// Scrollable, accessible choices from the provider's live task-specific catalog.
class RemoteModelOptions extends StatelessWidget {
  const RemoteModelOptions({
    super.key,
    required this.catalog,
    required this.query,
    required this.selectedModelId,
    required this.actions,
    required this.strings,
  });

  final RemoteModelsQuery query;
  final AsyncValue<List<RemoteModelInfo>> catalog;
  final String? selectedModelId;
  final ({ValueChanged<String> select, VoidCallback refresh}) actions;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) => MotionPane.sliver(
    value: (
      query,
      catalog.isLoading,
      catalog.hasError,
      catalog.asData?.value.isEmpty,
    ),
    sliver: _options(),
  );

  Widget _options() {
    if (catalog.isLoading) {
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
    if (catalog.hasError || catalog.requireValue.isEmpty) {
      return SliverToBoxAdapter(child: _recovery());
    }
    final models = catalog.requireValue;
    return SliverList.builder(
      itemCount: models.length,
      itemBuilder: (context, index) {
        final model = models[index];
        return RemoteModelOption(
          key: ValueKey(model.id),
          model: model,
          timing: query.forTranscription
              ? strings.dictationTiming(
                  DictationMode.forModel(query.provider, model.id),
                )
              : null,
          selected: model.id == selectedModelId,
          onActivate: () => actions.select(model.id),
        );
      },
    );
  }

  Widget _recovery() {
    final failed = catalog.hasError;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 216),
      child: StateMessage(
        icon: failed ? Icons.cloud_off_rounded : Icons.search_off_rounded,
        title: failed ? strings.modelLoadFailed : strings.noModels,
        detail: failed ? strings.modelLoadHelp : null,
        action: StateAction(
          onPressed: actions.refresh,
          label: failed ? strings.retry : strings.refreshModels,
        ),
      ),
    );
  }
}
