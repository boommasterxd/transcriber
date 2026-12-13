import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../data/models/transcript_note.dart';
import '../../../../services/processing/processing_profile.dart';
import '../../../../state/connections_controller.dart';
import '../../../../state/note_summary_controller.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/motion.dart';
import '../../../widgets/provider_logo.dart';
import '../../../widgets/voice_ribbon.dart';
import '../../settings/api_keys_screen.dart';

class SummaryAction extends ConsumerWidget {
  const SummaryAction({
    super.key,
    required this.note,
    required this.phase,
    required this.preview,
    this.automaticTarget,
  });

  final TranscriptNote note;
  final SummaryPhase phase;
  final bool preview;
  final StageInfo? automaticTarget;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final palette = context.palette;
    if (automaticTarget case final target?) {
      return Semantics(
        liveRegion: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: palette.accentSoft,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(
              children: [
                _mark(context),
                const SizedBox(width: 10),
                Expanded(child: _label(context, strings, target, false)),
              ],
            ),
          ),
        ),
      );
    }
    final controller = ref.watch(noteSummaryProvider(note.id).notifier);
    final target =
        controller.activeTarget ??
        ProcessingProfile.resolve(ref.watch(settingsControllerProvider))
            .summary;
    final connected =
        ref.watch(connectionsControllerProvider)[target.provider] ?? false;
    final needsKey =
        phase != SummaryPhase.saveFailed &&
        !phase.busy &&
        (!connected || phase == SummaryPhase.missingKey);
    return Semantics(
      liveRegion: phase != SummaryPhase.idle,
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [palette.accentSoft, palette.surface],
            ),
          ),
          child: InkWell(
            onTap: phase.busy
                ? null
                : () {
                    if (needsKey) {
                      _connect(context, ref);
                    } else {
                      controller.start(note, target, preview: preview);
                    }
                  },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
              child: Row(
                children: [
                  _mark(context),
                  const SizedBox(width: 10),
                  Expanded(child: _label(context, strings, target, needsKey)),
                  if (phase == SummaryPhase.requesting)
                    IconButton(
                      onPressed: controller.cancel,
                      tooltip: strings.cancel,
                      icon: const Icon(Icons.stop_circle_outlined),
                    )
                  else if (!phase.busy)
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        size: 20,
                        color: palette.action,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _mark(BuildContext context) => SizedBox(
    width: 42,
    child: AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 280),
      child: phase.busy
          ? const VoiceRibbon(height: 40, moving: true)
          : Icon(
              Icons.auto_awesome_rounded,
              color: context.palette.action,
              size: 25,
            ),
    ),
  );

  Widget _label(
    BuildContext context,
    AppStrings s,
    StageInfo target,
    bool needsKey,
  ) {
    final type = Theme.of(context).textTheme;
    final status = switch (phase) {
      SummaryPhase.failed => s.summaryFailedTitle,
      SummaryPhase.changed => s.summaryChanged,
      SummaryPhase.saveFailed => s.shareSaveFailed,
      _ => null,
    };
    final title = needsKey
        ? s.addKey
        : switch (phase) {
            SummaryPhase.requesting => s.shSummarize,
            SummaryPhase.saving => s.shareSaving,
            SummaryPhase.saveFailed => s.retrySummarySave,
            SummaryPhase.failed => s.retrySummary,
            _ => note.summaryError == null ? s.summarizeNote : s.retrySummary,
          };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (status != null)
          Text(
            status,
            style: type.bodySmall?.copyWith(color: context.palette.coralInk),
          ),
        Row(
          children: [
            Flexible(
              child: Text(
                title,
                style: type.titleSmall?.copyWith(
                  color: context.palette.accentDeep,
                ),
              ),
            ),
            if (phase.busy)
              const Padding(
                padding: EdgeInsets.only(left: 5),
                child: BusyDots(width: 18),
              ),
          ],
        ),
        if (phase != SummaryPhase.saveFailed &&
            phase != SummaryPhase.saving) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              ProviderLogo(provider: target.provider, size: 15),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  '${target.providerName} · ${target.name}',
                  style: type.bodySmall?.copyWith(color: context.palette.muted),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Future<void> _connect(BuildContext context, WidgetRef ref) async {
    await Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => const ApiKeysScreen()));
    if (context.mounted) ref.invalidate(noteSummaryProvider(note.id));
  }
}
