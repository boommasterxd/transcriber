import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../state/history_controller.dart';
import '../../../widgets/load_failure.dart';
import '../../../widgets/motion.dart';
import '../../../widgets/surfaces.dart';
import 'library_loading.dart';

class HistoryScroll extends ConsumerWidget {
  const HistoryScroll({
    super.key,
    required this.slivers,
    required this.strings,
    this.fadeTop = 18,
    this.fadeBottom = 30,
    this.trailingSpace = 0,
  });

  final List<Widget> slivers;
  final AppStrings strings;
  final double fadeTop;
  final double fadeBottom;
  final double trailingSpace;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(historyControllerProvider);
    final history = ref.read(historyControllerProvider.notifier);
    final feed = history.feedForQuery(value);
    final autoLoad = !value.isLoading && (feed?.canLoadMore ?? false);
    return FadeEdges(
      topHeight: fadeTop,
      bottomHeight: fadeBottom,
      builder: (context, controller) {
        void requestMoreAfterLayout() {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!context.mounted || !controller.hasClients) return;
            final position = controller.position;
            if (!position.hasContentDimensions || !_nearEnd(position)) return;
            ref.read(historyControllerProvider.notifier).loadMore();
          });
          WidgetsBinding.instance.ensureVisualUpdate();
        }

        if (autoLoad) requestMoreAfterLayout();
        return NotificationListener<Notification>(
          onNotification: (notification) {
            final metrics = switch (notification) {
              ScrollNotification(depth: 0, :final metrics) ||
              ScrollMetricsNotification(depth: 0, :final metrics) => metrics,
              _ => null,
            };
            if (autoLoad && metrics != null && _nearEnd(metrics)) {
              requestMoreAfterLayout();
            }
            return false;
          },
          child: CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            controller: controller,
            slivers: [...slivers, ..._status(value, feed, history)],
          ),
        );
      },
    );
  }

  bool _nearEnd(ScrollMetrics metrics) =>
      metrics.extentAfter <= metrics.viewportDimension / 2;

  Iterable<Widget> _status(
    AsyncValue<HistoryFeed> value,
    HistoryFeed? feed,
    HistoryController history,
  ) sync* {
    final empty = feed == null || feed.entries.isEmpty;
    if (value.isLoading || feed?.loadStatus == HistoryLoadStatus.loadingMore) {
      yield SliverToBoxAdapter(
        child: empty
            ? LibraryLoading(label: strings.historyLoading)
            : Padding(
                padding: const EdgeInsets.all(16),
                child: Center(child: BusyDots(label: strings.historyLoading)),
              ),
      );
    } else if (value.hasError ||
        feed?.loadStatus == HistoryLoadStatus.loadMoreFailed) {
      final failure = LoadFailure(
        message: strings.historyLoadFailed,
        strings: strings,
        compact: !empty,
        retry: value.hasError
            ? history.retry
            : () => history.loadMore(retryFailed: true),
      );
      if (empty) {
        yield SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: EdgeInsets.only(bottom: trailingSpace),
            child: failure,
          ),
        );
        return;
      }
      yield SliverToBoxAdapter(child: failure);
    }
    yield SliverToBoxAdapter(child: SizedBox(height: trailingSpace));
  }
}
