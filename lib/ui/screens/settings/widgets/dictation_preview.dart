import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../widgets/voice_ribbon.dart';
import '../../../widgets/pill_face.dart';

/// Keep the gradient on the shorter, vertical axis. A wide radial ramp can
/// show hard edges on the Linux software renderer.
BoxDecoration dictationGuideFrame(AppPalette palette) => BoxDecoration(
  borderRadius: BorderRadius.circular(AppTheme.radiusCard),
  gradient: LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [palette.accentSoft, palette.surface],
  ),
);

/// Rendered with the current palette so the diagram also previews theme changes.
class DictationPreview extends StatelessWidget {
  const DictationPreview({
    required this.pill,
    required this.title,
    required this.animate,
    super.key,
  });
  final bool animate;
  final bool pill;
  final String title;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: dictationGuideFrame(p),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
          ),
          ExcludeSemantics(
            child: SizedBox(
              height: 118,
              child: Center(
                child: Container(
                  width: 244,
                  margin: const EdgeInsets.symmetric(horizontal: 20),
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
                            Icon(AppIcons.arrowUp, size: 16, color: p.muted),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (pill)
                        const _TypingKeys()
                      else
                        _DictationPanel(animate: animate),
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
    return Stack(
      clipBehavior: Clip.none,
      children: [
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
        const Positioned(
          right: 8,
          top: -17,
          child: SizedBox(
            width: 76,
            height: 34,
            child: FittedBox(
              child: SizedBox(
                width: 126,
                height: 56,
                child: PillFace(child: PillMicrophone()),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DictationPanel extends StatelessWidget {
  const _DictationPanel({required this.animate});
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      children: [
        VoiceRibbon(height: 32, moving: animate),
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
              Icon(AppIcons.trash2, color: p.muted, size: 16),
              Expanded(
                child: Container(
                  height: 24,
                  decoration: BoxDecoration(
                    color: p.action,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Icon(AppIcons.square, size: 16, color: p.onAction),
                ),
              ),
              const Icon(AppIcons.pause, size: 16),
            ],
          ),
        ),
      ],
    );
  }
}
