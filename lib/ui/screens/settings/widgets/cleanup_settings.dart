import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/toast.dart';
import '../../../../data/catalog/model_name.dart';
import '../../../../data/models/remote_provider.dart';
import '../../../../data/models/speech_preferences.dart';
import '../../../../services/remote/provider_model_capabilities.dart';
import '../../../../state/settings_controller.dart';
import '../../../../state/speech_preferences_controller.dart';
import '../../../widgets/model_label.dart';
import '../../../widgets/provider_logo.dart';
import '../../../widgets/surfaces.dart';
import 'editor_confirmation.dart';
import 'remote_stage.dart';
import 'remote_stage_settings.dart';
import 'speech_choice.dart';
import 'text_format_choice.dart';

class CleanupSettings extends ConsumerWidget {
  const CleanupSettings({super.key, required this.value});
  final SpeechPreferences value;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider);
    final provider = settings.asrProvider;
    final id = settings.asrModelId(provider);
    final active = value.forProvider(provider);
    final s = ref.watch(stringsProvider);
    final type = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            AppTheme.cardInset,
            0,
            AppTheme.cardInset,
            AppTheme.cardGap,
          ),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: s.cleanupRecommendation, style: type.titleSmall),
                TextSpan(text: ' ${s.cleanupComparison}'),
              ],
            ),
            style: type.bodyMedium?.copyWith(color: context.palette.body),
          ),
        ),
        _CorrectionMode(
          mode: active.recordings,
          editor: active.selection(provider),
          dictation: false,
          // File requests can ask for spoken corrections using Gemini's
          // smart mode or the instructions sent to general audio models.
          smartRecording:
              provider == RemoteProviderId.google ||
              ProviderModelCapabilities.usesOpenAiAudioChat(id),
        ),
        SizedBox(height: AppTheme.cardGap),
        _CorrectionMode(
          mode: active.dictation,
          editor: active.selection(provider),
          dictation: true,
        ),
        SizedBox(height: AppTheme.cardGap),
        TextFormatChoice(value: active.format),
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: AppTheme.cardInset,
            vertical: AppTheme.cardGap,
          ),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  s.transcriptionTaskTitle,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              const SizedBox(width: 10),
              ProviderLogo(provider: provider, size: 18),
              const SizedBox(width: 10),
              Flexible(
                flex: 2,
                child: ModelLabel(
                  modelName(id),
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
            ],
          ),
        ),
        const RemoteStageSettings(stage: RemoteStage.cleanup),
      ],
    );
  }
}

class _CorrectionMode extends ConsumerWidget {
  const _CorrectionMode({
    required this.mode,
    required this.editor,
    required this.dictation,
    this.smartRecording = false,
  });
  final CleanupMode mode;
  final CleanupEditor editor;
  final bool dictation;
  final bool smartRecording;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final description = switch (mode) {
      CleanupMode.off => s.cleanupOffBody,
      CleanupMode.automatic when dictation => s.cleanupDictationBody,
      CleanupMode.automatic =>
        smartRecording ? s.cleanupSmartBody : s.cleanupAutoBody,
      CleanupMode.advanced => s.cleanupAdvancedBody,
    };
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SpeechChoice(
            title: dictation ? s.cleanupDictation : s.cleanupRecordings,
            icon: dictation ? AppIcons.keyboard : AppIcons.fileAudio,
            labels: [s.cleanupOff, s.cleanupAuto, s.cleanupAdvanced],
            selectedIndex: mode.index,
            onChanged: (index) => _select(context, ref, index),
          ),
          const SizedBox(height: 16),
          SpeechExample(
            before: dictation ? s.dictationSample : s.cleanupBefore,
            after: _exampleResult(s),
            description: description,
          ),
        ],
      ),
    );
  }

  String? _exampleResult(AppStrings s) {
    if (mode == CleanupMode.off) return null;
    if (dictation) return s.dictationResult;
    if (mode == CleanupMode.automatic && !smartRecording) return s.fillerResult;
    return s.cleanupAfter;
  }

  Future<void> _select(BuildContext context, WidgetRef ref, int index) async {
    final next = CleanupMode.values[index];
    if (mode == next) return;
    final s = ref.read(stringsProvider);
    if (next == CleanupMode.advanced) {
      final confirmed = await confirmEditor(
        context,
        s,
        editor,
        dictation: dictation,
      );
      if (!context.mounted || !confirmed) return;
    }
    final saved = await ref
        .read(speechPreferencesProvider.notifier)
        .select(
          next,
          dictation: dictation,
          confirmed: next == CleanupMode.advanced ? editor : null,
        );
    if (!saved && context.mounted) {
      showAppToast(
        s.wordSaveError,
        isError: true,
        messenger: ScaffoldMessenger.maybeOf(context),
      );
    }
  }
}
