import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../state/history_controller.dart';
import '../../../widgets/load_failure.dart';
import '../../../widgets/motion.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/surfaces.dart';
import 'library_loading.dart';

class HistoryScroll extends ConsumerWidget {
  const HistoryScroll({
    super.key,
    required this.slivers,
    required this.strings,
    required this.emptyView,
    this.trailingSpace = 0,
  });

  final List<Widget> slivers;
  final AppStrings strings;
  final Widget? emptyView;
  final double trailingSpace;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(historyControllerProvider);
    final history = ref.read(historyControllerProvider.notifier);
    final feed = history.feedForQuery(value);
    final failed = feed?.loadStatus == HistoryLoadStatus.loadPreviousFailed;
    // A fling can leave the entire retained page outside the viewport.
    return Column(
      children: [
        MotionReveal(
          child: failed
              ? ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * .45,
                  ),
                  child: SingleChildScrollView(
                    primary: false,
                    child: LoadFailure(
                      message: strings.historyLoadFailed,
                      strings: strings,
                      compact: true,
                      retry: () =>
                          history.loadMore(previous: true, retryFailed: true),
                    ),
                  ),
                )
              : null,
        ),
        Expanded(child: _list(value, feed, history)),
      ],
    );
  }

  Widget _list(
    AsyncValue<HistoryFeed> value,
    HistoryFeed? feed,
    HistoryController history,
  ) {
    final autoLoad = !value.isLoading && (feed?.canLoadMore ?? false);
    return FadeEdges(
      topHeight: 16,
      bottomHeight: trailingSpace,
      builder: (context, controller) {
        var scheduled = false;
        void requestMoreAfterLayout() {
          if (scheduled) return;
          scheduled = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            scheduled = false;
            if (!context.mounted || !controller.hasClients) return;
            final position = controller.position;
            if (!position.hasContentDimensions || !_nearEnd(position)) return;
            history.loadAdjacent(feed);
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
            key: ValueKey(history.query.toLowerCase()),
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
      if (empty) {
        yield _fill(LibraryLoading(label: strings.historyLoading));
        return;
      }
      yield SliverToBoxAdapter(
        child: Padding(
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
        yield _fill(failure);
        return;
      }
      yield SliverToBoxAdapter(child: failure);
    } else if (empty && emptyView != null) {
      yield SliverToBoxAdapter(child: emptyView);
      return;
    }
    yield SliverToBoxAdapter(child: SizedBox(height: trailingSpace));
  }

  Widget _fill(Widget child) {
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: trailingSpace),
        child: MotionSwap(value: child.runtimeType, child: child),
      ),
    );
  }
}
