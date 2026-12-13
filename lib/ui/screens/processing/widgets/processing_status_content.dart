import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../services/processing/processing_pipeline.dart';
import '../../../../services/processing/processing_profile.dart';
import '../../../../state/processing_controller.dart';
import '../../../widgets/motion.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/provider_logo.dart';
import '../../../widgets/surfaces.dart';
import '../../../widgets/voice_ribbon.dart';

/// Describes the actual provider work without estimating elapsed progress.
class ProcessingStatusContent extends StatelessWidget {
  const ProcessingStatusContent({
    super.key,
    required this.state,
    required this.strings,
    required this.profile,
    required this.summarize,
    this.fileName,
  });

  final ProcessingState state;
  final AppStrings strings;
  final ProcessingProfile profile;
  final bool summarize;
  final String? fileName;

  @override
  Widget build(BuildContext context) {
    final summary = state.step == ProcessingStep.summarizing;
    final cleaning = state.step == ProcessingStep.cleaning;
    final editor = state.editor;
    final type = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const VoiceRibbon(height: 124, moving: true),
        const SizedBox(height: 22),
        Semantics(
          header: true,
          liveRegion: true,
          child: MotionSize(
            alignment: Alignment.center,
            child: MotionSwap(
              value: state.step,
              child: SizedBox(
                width: double.infinity,
                child: Text(
                  switch (state.step) {
                    ProcessingStep.transcribing => strings.shTranscribe,
                    ProcessingStep.cleaning => strings.cleanupTitle,
                    ProcessingStep.summarizing => strings.shSummarize,
                  },
                  style: type.headlineMedium,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ),
        MotionReveal(
          child: fileName?.isNotEmpty == true
              ? Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    fileName!,
                    style: type.bodySmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                )
              : null,
        ),
        const SizedBox(height: 28),
        SurfaceCard(
          padding: EdgeInsets.symmetric(
            horizontal: MediaQuery.textScalerOf(context).scale(17) > 22
                ? 12
                : 20,
          ),
          child: Column(
            children: [
              _Stage(
                label: strings.shStep1,
                info: profile.asr,
                active: !summary && !cleaning,
                completed: summary || cleaning,
              ),
              MotionReveal(
                child: editor != null
                    ? Column(
                        children: [
                          Divider(height: 1, color: context.palette.line),
                          _Stage(
                            label: strings.cleanupTitle,
                            info: StageInfo(
                              name: editor.modelId,
                              provider: editor.provider,
                            ),
                            active: cleaning,
                            completed: summary,
                          ),
                        ],
                      )
                    : null,
              ),
              if (summarize) ...[
                Divider(height: 1, color: context.palette.line),
                _Stage(
                  label: strings.shStep2,
                  info: profile.summary,
                  active: summary,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Stage extends StatelessWidget {
  const _Stage({
    required this.label,
    required this.info,
    required this.active,
    this.completed = false,
  });

  final String label;
  final StageInfo info;
  final bool active;
  final bool completed;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final size = MediaQuery.textScalerOf(context).scale(17);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 17),
      child: LayoutBuilder(
        builder: (context, bounds) {
          final stacked = bounds.maxWidth < 38 + size * 9.2;
          final description = Column(
            crossAxisAlignment: stacked
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              Text(label, style: type.titleMedium),
              const SizedBox(height: 3),
              Text.rich(
                TextSpan(
                  children: [
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 5),
                        child: ProviderLogo(provider: info.provider, size: 15),
                      ),
                    ),
                    TextSpan(
                      text: [
                        info.providerName,
                        if (info.name.isNotEmpty) info.displayName,
                      ].join(' · '),
                    ),
                  ],
                ),
                style: type.bodySmall,
                textAlign: stacked ? TextAlign.center : TextAlign.start,
              ),
            ],
          );
          final marker = _marker(context.palette);
          if (stacked) {
            return Column(
              children: [marker, const SizedBox(height: 6), description],
            );
          }
          return Row(
            children: [
              marker,
              const SizedBox(width: 14),
              Expanded(child: description),
            ],
          );
        },
      ),
    );
  }

  Widget _marker(AppPalette palette) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: 24,
      child: MotionSwap(
        value: (active, completed),
        child: active
            ? const Center(child: BusyDots(width: 24))
            : Icon(
                completed ? Icons.check_circle_rounded : Icons.circle_outlined,
                size: 23,
                color: completed ? palette.accentDeep : palette.muted,
              ),
      ),
    ),
  );
}
