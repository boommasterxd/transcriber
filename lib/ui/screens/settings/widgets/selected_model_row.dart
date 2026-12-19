import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/hover_icon.dart';
import '../../../../data/catalog/remote_catalog.dart';
import '../../../../services/remote/remote_api_client.dart';
import '../../../../state/dictation_display.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/hover_group.dart';
import '../../../widgets/model_label.dart';
import '../../../widgets/motion.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/preference_layout.dart';
import '../../../widgets/provider_logo.dart';
import 'remote_stage.dart';

/// Shows a valid catalog name or an actionable status, never a fabricated choice.
class SelectedModelRow extends ConsumerWidget {
  const SelectedModelRow({
    super.key,
    required this.selection,
    required this.catalog,
    required this.onTap,
    required this.speed,
    required this.transcription,
  });

  final RemoteModelSelection selection;
  final AsyncValue<List<RemoteModelInfo>>? catalog;
  final VoidCallback onTap;
  final Widget speed;
  final bool transcription;

  ({String title, String? issue}) _content(AppStrings strings) {
    if (catalog == null) {
      return (title: strings.chooseModel, issue: null);
    }
    if (catalog!.isLoading && (!catalog!.hasValue || catalog!.hasError)) {
      return (title: strings.loading, issue: null);
    }
    if (catalog!.hasError) {
      return (title: strings.modelLoadStatus, issue: null);
    }
    final models = catalog!.value!;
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
    final timing =
        transcription && catalog?.hasValue == true && content.issue == null
        ? strings.dictationTiming(
            ref
                .watch(
                  dictationDisplayProvider((
                    provider: selection.provider,
                    pill: false,
                  )),
                )(selection.modelId)
                .mode,
          )
        : null;
    return HoverTarget(
      radius: PreferenceLayout.radius,
      child: InkWell(
        hoverColor: HoverGroup.ink(context),
        onTap: onTap,
        borderRadius: PreferenceLayout.radius,
        child: Padding(
          padding: PreferenceLayout.padding,
          child: Row(
            children: [
              MotionSwap(
                value: selection.provider,
                child: ProviderLogo(
                  provider: selection.provider,
                  size: isDesktop ? 22 : 28,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: _modelDetails(context, content.title, timing)),
              const SizedBox(width: 4),
              speed,
              const SizedBox(width: 6),
              SizedBox.square(
                dimension: 24,
                child: _indicator(context, strings, content.issue),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _indicator(BuildContext context, AppStrings strings, String? issue) {
    if (catalog?.isLoading == true) {
      return BusyDots(width: 24, label: strings.modelsLoading);
    }
    if (issue != null) {
      return Tooltip(
        message: issue,
        child: MotionIcon(AppIcons.info, color: context.palette.action),
      );
    }
    return const PreferenceIcon(AppIcons.chevronRight);
  }

  Widget _modelDetails(BuildContext context, String title, String? timing) {
    final provider = RemoteCatalog.provider(selection.provider).name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ModelLabel(
          title,
          style: TextStyle(
            fontSize: isDesktop ? 14 : 15,
            height: 1.4,
            fontWeight: FontWeight.w600,
            color: context.palette.ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          [provider, ?timing].join(' · '),
          style: TextStyle(
            fontSize: 13,
            height: 1.4,
            color: context.palette.body,
          ),
        ),
      ],
    );
  }
}
