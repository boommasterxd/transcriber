import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../state/history_controller.dart';
import '../../../../state/settings_controller.dart';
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
    if (entries == null) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: VoiceRibbon(moving: page.isLoading),
        ),
      );
    }
    if (entries.isEmpty && history.query.isNotEmpty) {
      return const SizedBox.shrink();
    }
    return HomeEmptyState(
      title: entries.isEmpty ? strings.emptyTitle : strings.tabEmptyTitle,
    );
  }
}
