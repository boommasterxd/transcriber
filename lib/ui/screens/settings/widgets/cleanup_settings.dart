import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/toast.dart';
import '../../../../data/catalog/model_name.dart';
import '../../../../data/models/speech_preferences.dart';
import '../../../../state/settings_controller.dart';
import '../../../../state/speech_preferences_controller.dart';
import '../../../widgets/model_label.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/preference_layout.dart';
import '../../../widgets/provider_logo.dart';
import '../../../widgets/segmented_control.dart';
import 'editor_confirmation.dart';
import 'remote_stage.dart';
import 'remote_stage_settings.dart';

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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CorrectionMode(
          title: s.cleanupRecordings,
          icon: AppIcons.fileAudio,
          mode: active.recordings,
          editor: active.selection(provider),
          dictation: false,
        ),
        const SizedBox(height: 14),
        _CorrectionMode(
          title: s.cleanupDictation,
          icon: AppIcons.keyboard,
          mode: active.dictation,
          editor: active.selection(provider),
          dictation: true,
        ),
        Padding(
          padding: PreferenceLayout.padding.copyWith(bottom: 4),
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
              Expanded(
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
    required this.title,
    required this.icon,
    required this.mode,
    required this.editor,
    required this.dictation,
  });
  final String title;
  final IconData icon;
  final CleanupMode mode;
  final CleanupEditor editor;
  final bool dictation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final settings = ref.watch(settingsControllerProvider);
    final provider = settings.asrProvider;
    final model = settings.asrModelId(provider);
    final smart =
        model == 'gemini-transcribe-1' || model == 'gemini-3.5-transcribe';
    final labels = [s.cleanupOff, s.cleanupAuto, s.cleanupAdvanced];
    final description = switch (mode) {
      CleanupMode.off => s.cleanupOffBody,
      CleanupMode.automatic when dictation => s.cleanupDictationBody,
      CleanupMode.automatic => smart ? s.cleanupSmartBody : s.cleanupAutoBody,
      CleanupMode.advanced => s.cleanupAdvancedBody,
    };
    return Padding(
      padding: PreferenceLayout.padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 22, color: p.action),
              const SizedBox(width: 10),
              Expanded(child: Text(title, style: t.titleMedium)),
            ],
          ),
          const SizedBox(height: 15),
          AnimatedSegmentedControl(
            options: [
              for (final label in labels)
                SegmentOption(label, semanticLabel: '$title, $label'),
            ],
            selectedIndex: mode.index,
            onChanged: (index) => _select(context, ref, index),
          ),
          const SizedBox(height: 12),
          MotionSize(
            child: MotionSwap(
              value: description,
              alignment: AlignmentDirectional.topStart,
              child: Text(
                description,
                style: t.bodyMedium?.copyWith(color: p.muted),
              ),
            ),
          ),
        ],
      ),
    );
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
