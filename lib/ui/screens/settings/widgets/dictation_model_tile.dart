import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../data/catalog/dictation_mode.dart';
import '../../../../data/catalog/model_name.dart';
import '../../../../data/catalog/remote_catalog.dart';
import '../../../../data/models/remote_provider.dart';
import '../../../../state/dictation_display.dart';
import '../../../../state/connections_controller.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/hover_group.dart';
import '../../../widgets/model_label.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/preference_layout.dart';
import '../../../widgets/provider_logo.dart';
import 'remote_stage.dart';
import 'remote_stage_settings.dart';

class DictationModelTile extends ConsumerWidget {
  const DictationModelTile({required this.pill, super.key});

  final bool pill;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final settings = ref.watch(settingsControllerProvider);
    final provider = settings.asrProvider;
    final modelId = settings.asrModelId(provider);
    final target = ref.watch(
      dictationDisplayProvider((provider: provider, pill: pill)),
    )(modelId);
    final dictationId = target.id;
    final connections = ref.watch(connectionsControllerProvider);
    final providers = RemoteCatalog.asrProviders
        .where((p) => connections[p] == true)
        .toList();
    final type = Theme.of(context).textTheme;
    return PreferenceLayout.focus(
      Material(
        type: MaterialType.transparency,
        child: InkWell(
          hoverColor: HoverGroup.ink(context),
          borderRadius: PreferenceLayout.radius,
          onTap: providers.isEmpty
              ? null
              : () => chooseRemoteModel(
                  RemoteStage.transcription,
                  context,
                  ref,
                  (provider: provider, modelId: modelId),
                  providers,
                  pill: pill,
                ),
          child: Padding(
            padding: PreferenceLayout.padding,
            child: Row(
              children: [
                MotionSwap(
                  value: provider,
                  child: ProviderLogo(provider: provider, size: 30),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(strings.dictationDefault, style: type.bodySmall),
                      const SizedBox(height: 2),
                      MotionSwap(
                        value: (provider, dictationId),
                        alignment: AlignmentDirectional.centerStart,
                        child: ModelLabel(
                          dictationId == modelId
                              ? ref.watch(transcriptionNameProvider)
                              : modelName(dictationId),
                          style: type.titleMedium,
                        ),
                      ),
                      const SizedBox(height: 3),
                      _DeliveryLabel(strings, provider, target.mode, pill),
                    ],
                  ),
                ),
                if (providers.isNotEmpty)
                  const PreferenceIcon(AppIcons.chevronRight),
              ],
            ),
          ),
        ),
      ),
      enabled: providers.isNotEmpty,
    );
  }
}

class _DeliveryLabel extends StatelessWidget {
  const _DeliveryLabel(this.strings, this.provider, this.mode, this.pill);
  final AppStrings strings;
  final RemoteProviderId provider;
  final DictationMode mode;
  final bool pill;

  @override
  Widget build(BuildContext context) {
    final name = RemoteCatalog.provider(provider).name;
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.35);
    final text = strings.dictationTransfer(mode, name, pill: pill);
    return MotionSize(
      alignment: AlignmentDirectional.topStart,
      child: MotionSwap(
        value: text,
        alignment: AlignmentDirectional.topStart,
        child: Text(text, style: style),
      ),
    );
  }
}
