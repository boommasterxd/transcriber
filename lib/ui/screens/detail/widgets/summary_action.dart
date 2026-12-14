import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../data/catalog/model_name.dart';
import '../../../../data/models/transcript_note.dart';
import '../../../../services/processing/processing_profile.dart';
import '../../../../state/connections_controller.dart';
import '../../../../state/note_summary_controller.dart';
import '../../../../state/settings_controller.dart';
import '../../../route_motion.dart';
import '../../../widgets/motion.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/model_label.dart';
import '../../../widgets/provider_logo.dart';
import '../../../widgets/reserved_space.dart';
import '../../../widgets/voice_ribbon.dart';
import '../../settings/api_keys_screen.dart';

/// Lay out the progress card and tabs in one slot. Large type can make the
/// tabs stack vertically, so use their actual layout rather than a fixed height.
class ReaderSectionControl extends StatelessWidget {
  const ReaderSectionControl({
    super.key,
    required this.tabs,
    required this.action,
    required this.progressLabel,
  });

  final Widget? tabs;
  final Widget? action;
  final String? progressLabel;

  @override
  Widget build(BuildContext context) {
    final choices = tabs;
    if (choices == null) return action ?? const SizedBox.shrink();
    final ready = action == null;
    final label = progressLabel;
    if (label == null) {
      return MotionSwap(value: ready, child: action ?? choices);
    }
    return MotionSwap(
      crossFade: true,
      value: ready,
      child: ready
          ? ReservedSpace(
              sample: SummaryAction.progressSize(context, label),
              child: choices,
            )
          : ReservedSpace(sample: motionContent(true, choices), child: action!),
    );
  }
}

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
    final palette = context.palette;
    final strings = ref.watch(stringsProvider);
    final corners = BorderRadius.circular(24);
    final decoration = BoxDecoration(
      borderRadius: corners,
      gradient: LinearGradient(colors: [palette.accentSoft, palette.surface]),
    );
    // The automatic step is a read-only status. Do not mount another summary
    // controller, ripple, focus handler or label transition for this note.
    if (automaticTarget case final target?) {
      return Semantics(
        liveRegion: true,
        child: DecoratedBox(
          decoration: decoration,
          child: _row(
            const SizedBox(
              width: 42,
              height: 40,
              child: VoiceRibbon(height: 40, moving: true),
            ),
            _label(context, strings, target, false),
          ),
        ),
      );
    }
    final controller = ref.watch(noteSummaryProvider(note.id).notifier);
    final target =
        controller.activeTarget ??
        ProcessingProfile.resolve(ref.watch(settingsControllerProvider))
            .summary;
    final needsKey =
        phase != SummaryPhase.saveFailed &&
        !phase.busy &&
        (phase == SummaryPhase.missingKey ||
            ref.watch(
              connectionsControllerProvider.select(
                (connections) => connections[target.provider] != true,
              ),
            ));
    void run() {
      if (needsKey) {
        _connect(context, ref);
      } else {
        controller.start(note, target, preview: preview);
      }
    }

    return Semantics(
      liveRegion: phase != SummaryPhase.idle,
      child: Material(
        color: palette.surface,
        borderRadius: corners,
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: decoration,
          child: InkWell(
            onTap: phase.busy ? null : run,
            child: _row(
              _mark(context),
              MotionSize(
                alignment: AlignmentDirectional.centerStart,
                child: MotionPane(
                  value: (phase, needsKey),
                  child: _label(context, strings, target, needsKey),
                ),
              ),
              _action(context, strings, controller.cancel),
            ),
          ),
        ),
      ),
    );
  }

  // Only measure the two text lines. No hidden animation or subscription.
  static Widget progressSize(BuildContext context, String label) {
    final type = Theme.of(context).textTheme;
    return _row(
      const SizedBox(width: 42, height: 40),
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 23),
            child: Text(label, style: type.titleSmall),
          ),
          const SizedBox(height: 4),
          Text(' ', style: type.bodySmall),
        ],
      ),
    );
  }

  static Widget _row(Widget mark, Widget label, [Widget? trailing]) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
    child: Row(
      children: [
        mark,
        const SizedBox(width: 10),
        Expanded(child: label),
        ?trailing,
      ],
    ),
  );

  Widget _action(
    BuildContext context,
    AppStrings strings,
    VoidCallback cancel,
  ) => SizedBox.square(
    dimension: kMinInteractiveDimension,
    child: MotionSwap(
      value: (phase == SummaryPhase.requesting, phase.busy),
      child: phase == SummaryPhase.requesting
          ? IconButton(
              onPressed: cancel,
              tooltip: strings.cancel,
              icon: const Icon(Icons.stop_circle_outlined),
            )
          : !phase.busy
          ? Padding(
              padding: const EdgeInsets.all(14),
              child: Icon(
                Icons.arrow_forward_rounded,
                size: 20,
                color: context.palette.action,
              ),
            )
          : const SizedBox.shrink(),
    ),
  );

  Widget _mark(BuildContext context) => SizedBox(
    width: 42,
    height: 40,
    child: MotionSwap(
      value: phase.busy,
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
                child: ModelLabel(
                  '${target.providerName} · ${modelName(target.name)}',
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
        .push<void>(fadeSlideRoute(context, const ApiKeysScreen()));
    if (context.mounted) ref.invalidate(noteSummaryProvider(note.id));
  }
}
