import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/fade_edges.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/toast.dart';
import '../../../../data/catalog/model_name.dart';
import '../../../../data/catalog/remote_catalog.dart';
import '../../../../data/models/speech_preferences.dart';
import '../../../../state/settings_controller.dart';
import '../../../../state/speech_preferences_controller.dart';
import '../../../widgets/app_bottom_sheet.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/model_label.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/provider_logo.dart';
import '../../../widgets/segmented_control.dart';
import '../../../widgets/surfaces.dart';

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
        _ModeCard(
          title: s.cleanupRecordings,
          icon: Icons.audio_file_outlined,
          mode: active.recordings,
          editor: active.selection(provider),
          dictation: false,
        ),
        const SizedBox(height: 14),
        _ModeCard(
          title: s.cleanupDictation,
          icon: Icons.keyboard_alt_outlined,
          mode: active.dictation,
          editor: active.selection(provider),
          dictation: true,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 18, 6, 4),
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
      ],
    );
  }
}

class _ModeCard extends ConsumerWidget {
  const _ModeCard({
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
    return SurfaceCard(
      padding: const EdgeInsets.all(16),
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

Future<bool> confirmEditor(
  BuildContext context,
  AppStrings s,
  CleanupEditor editor, {
  required bool dictation,
  bool changing = false,
}) async =>
    await showAppBottomSheet<bool>(
      context,
      useSafeArea: true,
      builder: (_) => _AdvancedSheet(s, editor, dictation, changing),
    ) ??
    false;

class _AdvancedSheet extends StatelessWidget {
  const _AdvancedSheet(this.s, this.editor, this.dictation, this.changing);
  final AppStrings s;
  final CleanupEditor editor;
  final bool dictation;
  final bool changing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    return AppBottomSheetFrame(
      child: FadingScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(s.cleanupTitle, style: t.headlineSmall),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                ProviderLogo(provider: editor.provider, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: ModelLabel(
                    '${RemoteCatalog.provider(editor.provider).name} · ${modelName(editor.modelId)}',
                    style: t.titleSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(dictation ? s.cleanupCostLive : s.cleanupCost),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.schedule_rounded, size: 18, color: p.accentDeep),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    dictation ? s.cleanupDelayLive : s.cleanupDelay,
                    style: t.bodyMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            if (!changing)
              SurfaceCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.cleanupExample,
                      style: t.labelLarge?.copyWith(color: p.accentDeep),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.cleanupBefore,
                      style: t.bodyMedium?.copyWith(color: p.muted),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Icon(
                        Icons.south_rounded,
                        size: 17,
                        color: p.action,
                      ),
                    ),
                    Text(s.cleanupAfter, style: t.titleMedium),
                  ],
                ),
              ),
            const SizedBox(height: 20),
            PillButton(
              label: changing ? s.shSave : s.cleanupConfirm,
              onTap: () => Navigator.pop(context, true),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(s.cancel),
            ),
          ],
        ),
      ),
    );
  }
}
