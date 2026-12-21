import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/fade_edges.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../state/history_controller.dart';
import '../../../../state/settings_controller.dart';
import '../../../desktop/window_frame.dart';
import '../../../widgets/voice_ribbon.dart';

class TabletEmptyPane extends ConsumerWidget {
  const TabletEmptyPane({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(historyControllerProvider);
    final history = ref.read(historyControllerProvider.notifier);
    final entries = history.feedForQuery(page)?.entries;
    if (entries == null || (entries.isEmpty && history.query.isNotEmpty)) {
      return WindowCaption.above(const SizedBox.expand());
    }
    final strings = ref.watch(stringsProvider);
    final title = entries.isEmpty ? strings.emptyTitle : strings.tabEmptyTitle;
    return WindowCaption.above(
      Center(
        child: FadingScrollView(
          contentWidth: AppTheme.readingWidth,
          primary: false,
          padding: EdgeInsets.fromLTRB(
            24,
            16,
            24,
            isDesktop ? AppTheme.captionHeight + 16 : 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (MediaQuery.heightOf(context) >= 400) ...[
                const _TranscriptSheets(),
                const SizedBox(height: 24),
              ],
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: context.palette.body,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TranscriptSheets extends StatelessWidget {
  const _TranscriptSheets();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final accent = palette.accent;
    Widget sheet(double angle, Color fill, [Widget? content]) =>
        Transform.rotate(
          angle: angle,
          child: Container(
            width: 82,
            height: 100,
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(14),
              border: palette.illustrationBorder,
            ),
            child: content,
          ),
        );
    return ExcludeSemantics(
      child: SizedBox(
        width: 124,
        height: 124,
        child: Stack(
          children: [
            Positioned(
              left: 14,
              top: 10,
              child: sheet(-.22, palette.accentSoft),
            ),
            Positioned(
              right: 12,
              bottom: 8,
              child: sheet(
                .1,
                Color.alphaBlend(accent.withValues(alpha: .06), palette.bg),
                _content(accent),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content(Color accent) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const VoiceRibbon(height: 32),
        const SizedBox(height: 9),
        for (final width in [54.0, 48.0, 32.0])
          Container(
            width: width,
            height: 3,
            margin: const EdgeInsets.only(bottom: 6),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: .44),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
      ],
    ),
  );
}
