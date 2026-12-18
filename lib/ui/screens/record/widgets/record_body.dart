import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatting.dart';
import '../../../../state/recording_controller.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/waveforms.dart';
import 'record_limit_hint.dart';

/// Main recording content, including status, timer, waveform, and limits.
class RecordBody extends StatelessWidget {
  const RecordBody({
    super.key,
    required this.active,
    required this.paused,
    required this.strings,
    required this.closing,
  });

  final bool active;
  final bool paused;
  final AppStrings strings;
  final RecordingState? closing;

  @override
  Widget build(BuildContext context) {
    final short = MediaQuery.sizeOf(context).height < 480;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 620),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: EdgeInsets.only(bottom: short ? 6 : 16),
              child: RecordStatusPill(
                paused: paused,
                finished: !active,
                strings: strings,
              ),
            ),
            _RecordTimer(closing),
            const SizedBox(height: 6),
            RecordLimitHint(strings: strings, closing: closing),
            SizedBox(height: short ? 10 : 42),
            _RecordWaveform(
              paused: paused || !active,
              short: short,
              closing: closing,
            ),
          ],
        ),
      ),
    );
  }
}

/// Displays whether recording is active or paused.
class RecordStatusPill extends StatelessWidget {
  const RecordStatusPill({
    super.key,
    required this.paused,
    required this.strings,
    required this.finished,
  });

  final bool finished;
  final bool paused;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final color = finished
        ? palette.mintInk
        : paused
        ? palette.muted
        : palette.coralInk;
    final dot = paused ? palette.faint : palette.coral;
    final background = finished
        ? palette.mintSoft
        : paused
        ? palette.chip
        : palette.coralSoft;
    return AnimatedContainer(
      curve: AppMotion.fade,
      duration: AppTheme.motion(context),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppTheme.radiusPill),
      ),
      child: MotionSize(
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 16,
              child: MotionSwap(
                value: finished,
                child: finished
                    ? Icon(AppIcons.check, color: color, size: 16)
                    : Center(
                        child: AnimatedContainer(
                          curve: AppMotion.fade,
                          duration: AppTheme.motion(context),
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            color: dot,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Semantics(
                container: true,
                liveRegion: true,
                child: MotionSwap(
                  value: (finished, paused),
                  child: Text(
                    finished
                        ? strings.recFinished
                        : paused
                        ? strings.recPaused
                        : strings.recording,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecordTimer extends ConsumerWidget {
  const _RecordTimer(this.closing);
  final RecordingState? closing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seconds =
        closing?.elapsedSec ??
        ref.watch<int>(
          recordingControllerProvider.select((state) => state.elapsedSec),
        );
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        formatDuration(seconds),
        style: AppTheme.mono(
          color: context.palette.ink,
          size: MediaQuery.sizeOf(context).height < 480 ? 42 : 76,
          weight: FontWeight.w500,
        ).copyWith(letterSpacing: -2.6, height: 1.1),
      ),
    );
  }
}

class _RecordWaveform extends ConsumerWidget {
  const _RecordWaveform({
    required this.paused,
    required this.short,
    required this.closing,
  });
  final RecordingState? closing;
  final bool short;

  final bool paused;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final levels =
        closing?.levels ??
        ref.watch<List<double>>(
          recordingControllerProvider.select((state) => state.levels),
        );
    return RecordWave(levels: levels, paused: paused, height: short ? 62 : 148);
  }
}
