import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/hover_icon.dart';
import '../../../../data/catalog/model_name.dart';
import '../../../../data/models/transcript_note.dart';
import '../../../../services/processing/processing_profile.dart';
import '../../../../state/connections_controller.dart';
import '../../../../state/note_summary_controller.dart';
import '../../../../state/settings_controller.dart';
import '../../../navigation_routes.dart';
import '../../../widgets/hover_group.dart';
import '../../../widgets/motion.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/model_label.dart';
import '../../../widgets/provider_logo.dart';
import '../../../widgets/voice_ribbon.dart';
import '../../settings/api_keys_screen.dart';

/// Lay out the progress card and tabs in one slot. Large type can make the
/// tabs stack vertically, so use their actual layout rather than a fixed height.
class ReaderSectionControl extends StatelessWidget {
  const ReaderSectionControl({
    super.key,
    required this.tabs,
    required this.action,
  });

  final Widget? tabs;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final choices = tabs;
    if (choices == null) return action ?? const SizedBox.shrink();
    return MotionSwap(
      alignment: Alignment.topCenter,
      value: action == null,
      child: action ?? choices,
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
          child: HoverTarget(
            enabled: !phase.busy,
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
      ),
    );
  }

  static Widget _row(Widget mark, Widget label, [Widget? trailing]) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
    dimension: AppTheme.controlExtent,
    child: MotionSwap(
      value: (phase == SummaryPhase.requesting, phase.busy),
      child: phase == SummaryPhase.requesting
          ? IconButton(
              onPressed: cancel,
              tooltip: strings.cancel,
              icon: const MotionIcon(AppIcons.circleStop),
            )
          : !phase.busy
          ? Padding(
              padding: EdgeInsets.all(isDesktop ? 7 : 14),
              child: MotionIcon(
                AppIcons.arrowRight,
                size: isDesktop ? 18 : 20,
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
          : MotionIcon(
              AppIcons.sparkles,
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
    await openSettingsRoute(context, initialPage: const ApiKeysScreen());
    if (context.mounted) ref.invalidate(noteSummaryProvider(note.id));
  }
}
