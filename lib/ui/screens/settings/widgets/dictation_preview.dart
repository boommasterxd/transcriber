import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/hover_icon.dart';
import '../../../widgets/voice_ribbon.dart';
import '../../../widgets/pill_face.dart';
import '../../../widgets/surfaces.dart';

/// Rendered with the current palette so the diagram also previews theme changes.
class DictationPreview extends StatelessWidget {
  const DictationPreview({required this.pill, required this.title, super.key});
  final bool pill;
  final String title;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final inset = AppTheme.cardInset;
    return SurfaceCard(
      highlighted: true,
      clip: true,
      padding: EdgeInsets.fromLTRB(inset, inset, inset, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: AppTheme.rowGap),
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
          ),
          ExcludeSemantics(
            child: SizedBox(
              height: pill ? null : 118,
              child: Center(
                heightFactor: 1,
                child: Container(
                  width: 244,
                  decoration: BoxDecoration(
                    color: p.bg,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(23),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: p.ink.withValues(alpha: .09),
                        blurRadius: 16,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        height: 28,
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                        decoration: BoxDecoration(
                          color: p.surface,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          children: [
                            Container(width: 2, height: 13, color: p.action),
                            const Spacer(),
                            MotionIcon(
                              AppIcons.arrowUp,
                              size: 16,
                              color: p.muted,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (pill)
                        const _TypingKeys()
                      else
                        const _DictationPanel(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TypingKeys extends StatelessWidget {
  const _TypingKeys();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        const Padding(
          padding: EdgeInsets.only(right: 6, bottom: 6),
          child: SizedBox(width: 184, child: RecordingPillPreview.mobile()),
        ),
        Container(
          decoration: BoxDecoration(
            color: p.chip,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
          ),
          padding: const EdgeInsets.all(5),
          child: Column(
            children: [
              for (final count in [10, 9, 8])
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: (10 - count) * 9.0),
                  child: Row(
                    children: [
                      for (var i = 0; i < count; i++)
                        Expanded(
                          child: Container(
                            margin: const EdgeInsets.all(2),
                            height: 15,
                            decoration: BoxDecoration(
                              color: p.bg,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DictationPanel extends StatelessWidget {
  const _DictationPanel();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      children: [
        const VoiceRibbon(height: 32, moving: true),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 8),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            spacing: 10,
            children: [
              MotionIcon(AppIcons.trash2, color: p.muted, size: 16),
              Expanded(
                child: Container(
                  height: 24,
                  decoration: BoxDecoration(
                    color: p.controlFill,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: MotionIcon(
                    AppIcons.square,
                    size: 16,
                    color: p.onControlFill,
                  ),
                ),
              ),
              const MotionIcon(AppIcons.pause, size: 16),
            ],
          ),
        ),
      ],
    );
  }
}

/// Show the expanded recording layout without mounting interactive controls
/// or starting a real timer. Only the illustrative ribbon repaints.
class RecordingPillPreview extends StatelessWidget {
  const RecordingPillPreview.desktop({super.key}) : _desktop = true;
  const RecordingPillPreview.mobile({super.key}) : _desktop = false;

  final bool _desktop;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: _desktop ? 410 : 308,
        height: _desktop ? AppTheme.desktopPillHeight : 56,
        child: PillFace(
          child: PillMicrophone(
            expansion: 1,
            discard: _control(context, AppIcons.trash2),
            pause: _control(context, AppIcons.pause),
            symbol: MotionIcon(AppIcons.square, size: AppTheme.toolbarIconSize),
            waveform: _wave(context),
          ),
        ),
      ),
    ),
  );

  Widget _control(BuildContext context, IconData icon) {
    final p = context.palette;
    return SizedBox.square(
      dimension: _desktop ? AppTheme.desktopPillHeight : 48,
      child: Center(
        child: MotionIcon(
          icon,
          size: _desktop || icon == AppIcons.pause
              ? AppTheme.toolbarIconSize
              : 22,
          color: _desktop ? p.ink : p.muted,
        ),
      ),
    );
  }

  Widget _wave(BuildContext context) {
    final ribbon = VoiceRibbon(height: _desktop ? 34 : 40, moving: true);
    if (!_desktop) return ribbon;
    return Row(
      children: [
        Expanded(child: ribbon),
        const SizedBox(width: 10),
        Text(
          '00:12',
          textScaler: TextScaler.noScaling,
          style: AppTheme.mono(
            color: context.palette.ink,
            size: 14,
            weight: FontWeight.w500,
          ),
        ),
        const SizedBox(width: 10),
      ],
    );
  }
}
