import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../state/history_controller.dart';
import '../../../widgets/surfaces.dart';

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
            controller: controller,
            slivers: [
              ...slivers,
              SliverToBoxAdapter(
                child: _HistoryStatus(
                  loading:
                      value.isLoading ||
                      feed?.loadStatus == HistoryLoadStatus.loadingMore,
                  retry: value.hasError
                      ? history.retry
                      : feed?.loadStatus == HistoryLoadStatus.loadMoreFailed
                      ? () => history.loadMore(retryFailed: true)
                      : null,
                  strings: strings,
                ),
              ),
              SliverToBoxAdapter(child: SizedBox(height: trailingSpace)),
            ],
          ),
        );
      },
    );
  }

  bool _nearEnd(ScrollMetrics metrics) =>
      metrics.extentAfter <= metrics.viewportDimension / 2;
}

class _HistoryStatus extends StatelessWidget {
  const _HistoryStatus({
    required this.loading,
    required this.retry,
    required this.strings,
  });

  final bool loading;
  final VoidCallback? retry;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: LinearProgressIndicator(semanticsLabel: strings.historyLoading),
      );
    }
    if (retry == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Semantics(
            liveRegion: true,
            child: Text(strings.historyLoadFailed, textAlign: TextAlign.center),
          ),
          TextButton.icon(
            onPressed: retry,
            icon: const Icon(Icons.refresh),
            label: Text(strings.retry),
          ),
        ],
      ),
    );
  }
}
