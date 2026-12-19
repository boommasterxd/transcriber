import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_theme.dart';
import '../../../services/desktop/windows_setup.dart';
import '../../widgets/buttons.dart';
import '../../widgets/motion.dart';

/// The button itself tracks completed setup stages, never elapsed time.
class InstallerFooter extends StatelessWidget {
  const InstallerFooter({
    super.key,
    required this.phase,
    required this.strings,
    required this.actions,
  });

  final InstallPhase? phase;
  final AppStrings strings;
  final Widget Function() actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppTheme.rowGap),
    child: MotionLoop(
      period: AppMotion.indicators,
      enabled: phase != null && phase != InstallPhase.complete,
      builder: (time) => _content(context, time),
    ),
  );

  Widget _content(BuildContext context, Animation<double> time) {
    final current = phase;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final complete = current == InstallPhase.complete;
    final label = switch (current) {
      null => null,
      InstallPhase.checking => strings.installerChecking,
      InstallPhase.copying => strings.installerCopying,
      InstallPhase.registering ||
      InstallPhase.complete => strings.installerRegistering,
    };
    // Both layers share one dot clock. Only the clip changes during the fill.
    final palette = context.palette;
    final base = label == null ? actions() : _layer(palette, time, label);
    final filled = label == null
        ? null
        : _layer(palette, time, label, filled: true);
    // Keep an idle origin even if the folder check finishes before a frame.
    // A motion preference change resumes at the current stage without replay.
    return TweenAnimationBuilder<double>(
      key: ValueKey(reduced && current != null),
      tween: Tween(end: (current?.index ?? 0) / InstallPhase.complete.index),
      duration: current == null || reduced
          ? Duration.zero
          : complete
          ? AppMotion.swap
          : AppMotion.brand,
      curve: AppMotion.travel,
      builder: (context, progress, _) {
        if (label == null) return base;
        if (complete && progress == 1) return actions();
        return Semantics(
          container: true,
          liveRegion: true,
          excludeSemantics: true,
          label: label,
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              base,
              ClipRect(clipper: _FillClip(progress), child: filled),
            ],
          ),
        );
      },
    );
  }

  Widget _layer(
    AppPalette palette,
    Animation<double> time,
    String label, {
    bool filled = false,
  }) {
    final ink = filled ? palette.onButtonFill : palette.body;
    return Container(
      constraints: BoxConstraints(minHeight: AppTheme.controlExtent),
      padding: AppTheme.actionPadding,
      decoration: palette.buttonSurface(filled: filled),
      child: PillLabel(
        label,
        color: ink,
        indicator: BusyDots(
          color: filled ? ink : palette.action,
          animation: time,
        ),
      ),
    );
  }
}

class _FillClip extends CustomClipper<Rect> {
  const _FillClip(this.progress);

  final double progress;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * progress, size.height);

  @override
  bool shouldReclip(_FillClip oldClipper) => oldClipper.progress != progress;
}
