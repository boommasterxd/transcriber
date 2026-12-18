import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/fade_edges.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/processing_speed.dart';
import '../../../../state/settings_controller.dart';
import '../../../../state/speech_preferences_controller.dart';
import '../../../widgets/app_bottom_sheet.dart';
import '../../../widgets/dialog_heading.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/segmented_control.dart';
import '../../../widgets/preference_layout.dart';

class ModelSpeedButton extends ConsumerWidget {
  const ModelSpeedButton({
    super.key,
    required this.compact,
    required this.stage,
    required this.selection,
    required this.available,
    required this.loading,
  });

  final bool compact;
  final RemoteStage stage;
  final RemoteModelSelection selection;
  final bool available;
  final bool loading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final preferences = ref.watch(speechPreferencesProvider);
    final speeds = preferences.value?.speeds;
    final reason = _disabledReason(s, preferences);
    final enabled = reason == null;
    final selected =
        speeds?.forModel(stage, selection.provider, selection.modelId) ??
        ProcessingSpeed.standard;
    final labels = [s.speedStandard, s.speedFast, s.speedUltra];
    final task = switch (stage) {
      RemoteStage.transcription => s.transcriptionTaskTitle,
      RemoteStage.summary => s.setLlm,
      RemoteStage.cleanup => s.cleanupTitle,
    };
    final description = '$task, ${s.speedGroup}, ${labels[selected.index]}';
    final palette = context.palette;
    final iconOnly = compact || MediaQuery.textScalerOf(context).scale(13) > 14;
    return Semantics(
      enabled: enabled,
      button: true,
      label: enabled ? description : '$description. $reason',
      child: Tooltip(
        message: enabled ? description : reason,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        margin: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: palette.ink,
          borderRadius: BorderRadius.circular(18),
        ),
        textStyle: TextStyle(
          color: palette.bg,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        excludeFromSemantics: true,
        triggerMode: enabled
            ? TooltipTriggerMode.longPress
            : TooltipTriggerMode.tap,
        child: InkWell(
          key: ValueKey('speed-${stage.name}'),
          borderRadius: PreferenceLayout.radius,
          onTap: enabled ? () => _choose(context, ref, task, selected) : null,
          child: _Badge(
            text: iconOnly && selected == ProcessingSpeed.standard
                ? s.speedStandardShort
                : labels[selected.index],
            compact: iconOnly,
            selected: selected,
            enabled: enabled,
          ),
        ),
      ),
    );
  }

  String? _disabledReason(AppStrings s, AsyncValue<Object> preferences) {
    if (loading || preferences.isLoading) return s.loading;
    if (preferences.hasError) return s.speechReadFailed;
    if (!available) return s.modelUnavailable;
    final max = maximumSpeed(stage, selection.provider, selection.modelId);
    return max == ProcessingSpeed.standard ? s.speedUnavailable : null;
  }

  Future<void> _choose(
    BuildContext context,
    WidgetRef ref,
    String task,
    ProcessingSpeed selected,
  ) async {
    final s = ref.read(stringsProvider);
    final choice = await showAppBottomSheet<ProcessingSpeed>(
      context,
      useSafeArea: true,
      builder: (context) => _SpeedSheet(
        strings: s,
        task: task,
        selected: selected,
        model: selection,
        stage: stage,
      ),
    );
    if (choice == null || choice == selected || !context.mounted) return;
    await ref
        .read(speechPreferencesProvider.notifier)
        .setSpeed(stage, selection, choice);
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.text,
    required this.compact,
    required this.selected,
    required this.enabled,
  });
  final String text;
  final bool compact;
  final ProcessingSpeed selected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final active = selected != ProcessingSpeed.standard;
    final color = !enabled
        ? p.muted.withValues(alpha: 0.65)
        : active
        ? p.accentDeep
        : p.body;
    return ExcludeSemantics(
      child: SizedBox(
        height: AppTheme.controlExtent,
        width: compact ? AppTheme.controlExtent : 102,
        child: Center(
          child: AnimatedContainer(
            duration: AppTheme.motion(context),
            curve: AppMotion.fade,
            width: compact ? (isDesktop ? AppTheme.controlExtent : 42) : 100,
            padding: EdgeInsets.symmetric(
              horizontal: isDesktop && compact ? 3 : 6,
              vertical: isDesktop ? 5 : 7,
            ),
            decoration: BoxDecoration(
              color: active && enabled ? p.accentSoft : Colors.transparent,
              border: Border.all(color: p.line),
              borderRadius: PreferenceLayout.radius,
            ),
            child: MotionSwap(
              value: (selected, enabled),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (active) _SpeedMark(selected, color: color),
                  if (!compact || !active) ...[
                    if (active) const SizedBox(width: 3),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          text,
                          style: TextStyle(
                            color: color,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SpeedMark extends StatelessWidget {
  const _SpeedMark(this.speed, {this.color});

  final ProcessingSpeed speed;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final bolt = Icon(AppIcons.zap, size: 17, color: color);
    if (speed == ProcessingSpeed.fast) return bolt;
    return SizedBox(
      width: 26,
      height: 17,
      child: Stack(
        children: [
          bolt,
          Positioned(right: 0, child: bolt),
        ],
      ),
    );
  }
}

class _SpeedSheet extends StatelessWidget {
  const _SpeedSheet({
    required this.strings,
    required this.task,
    required this.model,
    required this.selected,
    required this.stage,
  });
  final AppStrings strings;
  final String task;
  final RemoteStage stage;
  final RemoteModelSelection model;
  final ProcessingSpeed selected;

  bool _supports(ProcessingSpeed speed) =>
      supportsSpeed(stage, model.provider, model.modelId, speed);

  @override
  Widget build(BuildContext context) {
    final labels = [
      strings.speedStandard,
      strings.speedFast,
      strings.speedUltra,
    ];
    final theme = Theme.of(context).textTheme;
    final title = Semantics(
      header: true,
      child: Text('${strings.speedGroup} · $task', style: theme.titleLarge),
    );
    return AppBottomSheetFrame(
      desktopHeader: DialogHeading(title),
      child: FadingScrollView(
        color: isDesktop ? DialogTheme.of(context).backgroundColor : null,
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!isDesktop) ...[title, const SizedBox(height: 18)],
            AnimatedSegmentedControl(
              selectedIndex: selected.index,
              keepIcons: true,
              options: [
                for (final speed in ProcessingSpeed.values)
                  SegmentOption(
                    labels[speed.index],
                    icon: speed == ProcessingSpeed.standard
                        ? null
                        : _SpeedMark(speed),
                    key: ValueKey('speed-${stage.name}-${speed.name}'),
                    enabled: _supports(speed),
                    semanticLabel: _supports(speed)
                        ? labels[speed.index]
                        : '${labels[speed.index]}. ${strings.speedUnavailable}',
                  ),
              ],
              onChanged: (index) =>
                  Navigator.of(context).pop(ProcessingSpeed.values[index]),
            ),
            const SizedBox(height: 12),
            Text(
              strings.speedCost,
              style: theme.bodyMedium?.copyWith(color: context.palette.muted),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
