import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/fade_edges.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../state/history_controller.dart';
import '../../../../state/settings_controller.dart';
import '../../../desktop/window_frame.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/voice_ribbon.dart';
import 'home_actions.dart';

class TabletEmptyPane extends ConsumerWidget {
  const TabletEmptyPane({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(historyControllerProvider);
    final history = ref.read(historyControllerProvider.notifier);
    final entries = history.feedForQuery(page)?.entries;
    final strings = ref.watch(stringsProvider);
    final title =
        entries == null || (entries.isEmpty && history.query.isNotEmpty)
        ? null
        : entries.isEmpty
        ? strings.emptyTitle
        : strings.tabEmptyTitle;
    return WindowCaption.above(
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppTheme.readingWidth),
          child: FadingScrollView(
            primary: false,
            child: MotionSwap(
              value: title,
              child: title != null
                  ? HomeEmptyState(title: title)
                  : ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: VoiceRibbon(moving: page.isLoading),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
