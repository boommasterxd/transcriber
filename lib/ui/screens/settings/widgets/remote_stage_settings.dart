import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_palette.dart';
import '../../../../core/toast.dart';
import '../../../../data/models/remote_provider.dart';
import '../../../../data/models/speech_preferences.dart';
import '../../../../services/remote/remote_model_info.dart';
import '../../../../state/connections_controller.dart';
import '../../../../state/remote_models_provider.dart';
import '../../../../state/settings_controller.dart';
import '../../../../state/speech_preferences_controller.dart';
import '../../../widgets/motion.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/surfaces.dart';
import 'cleanup_settings.dart';
import 'model_speed_button.dart';
import 'model_task_header.dart';
import 'remote_model_sheet.dart';
import 'remote_stage.dart';
import 'selected_model_row.dart';

/// One complete task card, shared by setup and everyday model settings.
class RemoteStageSettings extends ConsumerWidget {
  const RemoteStageSettings({
    super.key,
    required this.stage,
    this.allowedProviders,
  });

  final RemoteStage stage;
  final List<RemoteProviderId>? allowedProviders;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider);
    final cleanup = stage == RemoteStage.cleanup;
    final speech = cleanup ? ref.watch(speechPreferencesProvider) : null;
    final preferences = speech?.value?.forProvider(settings.asrProvider);
    final inactive = cleanup && preferences?.advanced != true;
    return inactive
        ? _inactive(context, ref, speech!)
        : _card(context, ref, preferences?.editor);
  }

  Widget _inactive(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<SpeechPreferences> speech,
  ) {
    final s = ref.watch(stringsProvider);
    final muted = context.palette.muted;
    return SurfaceCard(
      child: ListTile(
        enabled: false,
        leading: Icon(Icons.spellcheck_rounded, color: muted),
        title: Text(
          s.cleanupTitle,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(color: muted),
        ),
        trailing: speech.isLoading
            ? const BusyDots()
            : speech.hasError
            ? IconButton(
                tooltip: s.retry,
                icon: Icon(
                  Icons.refresh_rounded,
                  color: context.palette.accentDeep,
                ),
                onPressed: () => ref.invalidate(speechPreferencesProvider),
              )
            : null,
        subtitle: Text(
          speech.isLoading
              ? s.loading
              : speech.hasError
              ? s.speechReadFailed
              : s.cleanupInactive,
          style: TextStyle(color: muted),
        ),
      ),
    );
  }

  Widget _card(BuildContext context, WidgetRef ref, CleanupEditor? editor) {
    final settings = ref.watch(settingsControllerProvider);
    final connections = ref.watch(connectionsControllerProvider);
    final transcription = stage.forTranscription;
    final enabled = stage != RemoteStage.summary || settings.summarizeEnabled;
    final provider =
        editor?.provider ??
        (transcription ? settings.asrProvider : settings.summaryProvider);
    final selection =
        editor ??
        (
          provider: provider,
          modelId: transcription
              ? settings.asrModelId(provider)
              : settings.summaryModelId(provider),
        );
    final providers = (allowedProviders ?? RemoteProviderId.values)
        .where((provider) => connections[provider] ?? false)
        .toList();
    final catalog = enabled && (connections[provider] ?? false)
        ? ref.watch(
            remoteModelsProvider((
              provider: provider,
              forTranscription: transcription,
            )),
          )
        : null;
    return SurfaceCard(
      clip: true,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ModelTaskHeader(
              stage: stage,
              enabled: enabled,
              onToggle: ref
                  .read(settingsControllerProvider.notifier)
                  .setSummarizeEnabled,
            ),
            MotionReveal(
              child: enabled && providers.isNotEmpty
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Divider(height: 1, color: context.palette.line),
                        LayoutBuilder(
                          builder: (context, bounds) => SelectedModelRow(
                            transcription: transcription,
                            key: ValueKey('model-row-${stage.name}'),
                            selection: selection,
                            catalog: catalog,
                            onTap: () => chooseRemoteModel(
                              stage,
                              context,
                              ref,
                              selection,
                              providers,
                            ),
                            speed: ModelSpeedButton(
                              compact: bounds.maxWidth < 364,
                              stage: stage,
                              selection: selection,
                              loading: catalog?.isLoading ?? false,
                              available: _contains(catalog, selection.modelId),
                            ),
                          ),
                        ),
                      ],
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  bool _contains(AsyncValue<List<RemoteModelInfo>>? catalog, String id) {
    if (catalog == null || catalog.hasError) return false;
    return catalog.value?.any((model) => model.id == id) ?? false;
  }
}

Future<void> chooseRemoteModel(
  RemoteStage stage,
  BuildContext context,
  WidgetRef ref,
  RemoteModelSelection selection,
  List<RemoteProviderId> providers, {
  bool pill = false,
}) async {
  final choice = await showRemoteModelSheet(
    context,
    stage: stage,
    selection: selection,
    allowedProviders: providers,
    pill: pill,
  );
  if (choice == null || !context.mounted) return;
  if (stage != RemoteStage.cleanup) {
    return _saveChoice(stage, context, ref, choice);
  }
  final editor = (provider: choice.provider, modelId: choice.modelId);
  if (editor == selection) return;

  // The closing picker may be the only listener for the new provider.
  final subscription = ref.listenManual(
    remoteModelsProvider((provider: choice.provider, forTranscription: false)),
    (_, _) {},
  );
  try {
    final settings = ref.read(settingsControllerProvider);
    final speech = ref
        .read(speechPreferencesProvider)
        .value
        ?.forProvider(settings.asrProvider);
    final confirmed = await confirmEditor(
      context,
      ref.read(stringsProvider),
      editor,
      dictation: speech?.dictation == CleanupMode.advanced,
      changing: true,
    );
    if (!context.mounted || !confirmed) return;
    await _saveChoice(stage, context, ref, choice);
  } finally {
    subscription.close();
  }
}

Future<void> _saveChoice(
  RemoteStage stage,
  BuildContext context,
  WidgetRef ref,
  RemoteModelChoice choice,
) async {
  final connections = ref.read(connectionsControllerProvider.notifier);
  bool credentialIsCurrent() =>
      connections.isConnected(choice.provider) &&
      connections.catalogRevision(choice.provider) == choice.credentialRevision;

  final catalog = ref.read(
    remoteModelsProvider((
      provider: choice.provider,
      forTranscription: stage.forTranscription,
    )),
  );
  if (!credentialIsCurrent() ||
      catalog.isLoading ||
      catalog.hasError ||
      !(catalog.asData?.value.any((model) => model.id == choice.modelId) ??
          false)) {
    _showUnavailable(context, ref);
    return;
  }
  if (stage == RemoteStage.cleanup) {
    final saved = await ref.read(speechPreferencesProvider.notifier).setEditor((
      provider: choice.provider,
      modelId: choice.modelId,
    ), choice.credentialRevision);
    if (!saved && context.mounted) _showUnavailable(context, ref);
    return;
  }
  final controller = ref.read(settingsControllerProvider.notifier);
  final saved = stage.forTranscription
      ? await controller.setAsrSelection(
          choice.provider,
          choice.modelId,
          credentialRevision: choice.credentialRevision,
        )
      : await controller.setSummarySelection(
          choice.provider,
          choice.modelId,
          credentialRevision: choice.credentialRevision,
        );
  if (!saved && context.mounted && !credentialIsCurrent()) {
    _showUnavailable(context, ref);
  }
}

void _showUnavailable(BuildContext context, WidgetRef ref) => showAppToast(
  ref.read(stringsProvider).modelLoadFailed,
  isError: true,
  messenger: ScaffoldMessenger.maybeOf(context),
);
