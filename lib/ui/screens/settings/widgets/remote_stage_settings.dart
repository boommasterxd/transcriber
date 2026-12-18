import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../data/catalog/dictation_mode.dart';
import '../../../../data/catalog/remote_catalog.dart';
import '../../../widgets/app_switch.dart';
import '../../../../core/toast.dart';
import '../../../../data/models/app_settings.dart';
import '../../../../data/models/remote_provider.dart';
import '../../../../data/models/speech_preferences.dart';
import '../../../../services/remote/remote_model_info.dart';
import '../../../../state/connections_controller.dart';
import '../../../../state/remote_models_provider.dart';
import '../../../../state/settings_controller.dart';
import '../../../../state/speech_preferences_controller.dart';
import 'editor_confirmation.dart';
import 'model_speed_button.dart';
import 'model_task_header.dart';
import 'remote_model_sheet.dart';
import 'remote_stage.dart';
import 'selected_model_row.dart';
import 'settings_rows.dart';

/// A model and its speed, shared by setup, model selection and text cleanup.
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
    final selection = _selection(settings, ref);
    if (selection == null) return const SizedBox.shrink();
    final connections = ref.watch(connectionsControllerProvider);
    final providers = (allowedProviders ?? RemoteProviderId.values)
        .where((provider) => connections[provider] ?? false)
        .toList();
    if (stage == RemoteStage.cleanup && providers.isEmpty) {
      return const SizedBox.shrink();
    }
    final transcription = stage.forTranscription;
    final enabled = stage != RemoteStage.summary || settings.summarizeEnabled;
    final catalog = enabled && connections[selection.provider] == true
        ? ref.watch(
            remoteModelsProvider((
              provider: selection.provider,
              forTranscription: transcription,
            )),
          )
        : null;
    return SettingsRows(
      header: ModelTaskHeader(
        stage: stage,
        enabled: enabled,
        onToggle: ref
            .read(settingsControllerProvider.notifier)
            .setSummarizeEnabled,
      ),
      children: [
        if (enabled && providers.isNotEmpty)
          LayoutBuilder(
            builder: (context, bounds) => SelectedModelRow(
              transcription: transcription,
              key: ValueKey('model-row-${stage.name}'),
              selection: selection,
              catalog: catalog,
              onTap: () =>
                  chooseRemoteModel(stage, context, ref, selection, providers),
              speed: ModelSpeedButton(
                compact: bounds.maxWidth < 364,
                stage: stage,
                selection: selection,
                loading: catalog?.isLoading ?? false,
                available: _contains(catalog, selection.modelId),
              ),
            ),
          ),
        if (transcription &&
            connections[selection.provider] == true &&
            DictationMode.forModel(
              selection.provider,
              selection.modelId,
            ).streamsAudio)
          _recordingSwitch(ref, selection),
      ],
    );
  }

  Widget _recordingSwitch(WidgetRef ref, RemoteModelSelection selection) {
    final speech = ref.watch(speechPreferencesProvider).asData?.value;
    final strings = ref.watch(stringsProvider);
    return AppSwitchTile(
      title: Text(strings.recordingLive),
      subtitle: Text(
        strings.recordingLiveHint(
          RemoteCatalog.provider(selection.provider).name,
        ),
      ),
      value: speech?.streamsRecording(selection) ?? false,
      onChanged: speech == null
          ? null
          : (enabled) => ref
                .read(speechPreferencesProvider.notifier)
                .setLiveRecording(selection, enabled),
    );
  }

  RemoteModelSelection? _selection(AppSettings settings, WidgetRef ref) {
    if (stage == RemoteStage.cleanup) {
      final speech = ref.watch(speechPreferencesProvider).value;
      final active = speech?.forProvider(settings.asrProvider);
      return active?.advanced == true ? active?.editor : null;
    }
    final provider = stage.forTranscription
        ? settings.asrProvider
        : settings.summaryProvider;
    return (
      provider: provider,
      modelId: stage.forTranscription
          ? settings.asrModelId(provider)
          : settings.summaryModelId(provider),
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
