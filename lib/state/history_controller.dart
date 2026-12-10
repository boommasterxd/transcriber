import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/note_history.dart';
import '../data/repositories/notes_repository.dart';
import 'providers.dart';

enum HistoryLoadStatus { idle, loadingMore, loadMoreFailed }

final class HistoryFeed {
  const HistoryFeed(this._page, [this.loadStatus = HistoryLoadStatus.idle]);

  final HistoryPage _page;
  final HistoryLoadStatus loadStatus;

  List<NoteHistoryEntry> get entries => _page.entries;
  int? get totalCount => _page.totalCount;

  bool get canLoadMore => _page.hasNext && loadStatus == HistoryLoadStatus.idle;

  HistoryFeed _append(HistoryPage next) => HistoryFeed(
    HistoryPage(
      entries: List.unmodifiable([...entries, ...next.entries]),
      hasNext: next.hasNext,
      hasPrevious: false,
      filter: next.filter,
      revision: next.revision,
      totalCount: totalCount ?? next.totalCount,
    ),
  );
}

/// Appends bounded metadata batches and loads the exact total separately.
class HistoryController extends AsyncNotifier<HistoryFeed> {
  String _query = '';
  int _generation = 0;
  int? _countingGeneration;

  String get query => _query;

  HistoryFeed? feedForQuery(AsyncValue<HistoryFeed> value) {
    final feed = value.value;
    return feed?._page.filter == _query.toLowerCase() ? feed : null;
  }

  @override
  Future<HistoryFeed> build() async {
    _generation++;
    final repository = ref.read(notesRepositoryProvider);
    listenSelf((_, next) => _ensureTotal(repository, next));
    return HistoryFeed(await repository.loadHistoryPage(query: _query));
  }

  void search(String query) {
    final changed = query.toLowerCase() != _query.toLowerCase();
    _query = query;
    if (changed) retry();
  }

  void refreshIfChanged(int revision) {
    if (feedForQuery(state)?._page.revision == revision) {
      _ensureTotal(ref.read(notesRepositoryProvider), state);
    } else {
      retry();
    }
  }

  void retry() {
    _generation++;
    ref.invalidateSelf();
  }

  Future<void> loadMore({bool retryFailed = false}) async {
    final feed = feedForQuery(state);
    if (state.isLoading || feed == null || feed.entries.isEmpty) return;
    if (!feed.canLoadMore &&
        !(retryFailed && feed.loadStatus == HistoryLoadStatus.loadMoreFailed)) {
      return;
    }

    final generation = _generation;
    final scope = ref;
    final repository = scope.read(notesRepositoryProvider);
    state = AsyncData(HistoryFeed(feed._page, HistoryLoadStatus.loadingMore));
    final result = await AsyncValue.guard(
      () => repository.loadHistoryPage(
        query: feed._page.filter,
        cursor: HistoryCursor.fromEntry(feed.entries.last),
      ),
    );
    if (!scope.mounted || generation != _generation) return;
    final current = state.requireValue;
    final next = result.value;
    if (next == null) {
      state = AsyncData(
        HistoryFeed(current._page, HistoryLoadStatus.loadMoreFailed),
      );
    } else if (next.revision != current._page.revision) {
      retry();
    } else {
      state = AsyncData(current._append(next));
    }
  }

  void _ensureTotal(NotesRepository repository, AsyncValue<HistoryFeed> value) {
    final feed = value.asData?.value;
    if (value.isLoading ||
        feed == null ||
        feed.totalCount != null ||
        _countingGeneration == _generation) {
      return;
    }
    _countingGeneration = _generation;
    unawaited(_loadTotal(repository, feed._page, _generation));
  }

  Future<void> _loadTotal(
    NotesRepository repository,
    HistoryPage page,
    int generation,
  ) async {
    final scope = ref;
    int? count;
    try {
      count = await repository.loadHistoryTotal(page);
    } catch (_) {
      // A failed count leaves the transcript list usable.
      return;
    } finally {
      if (_countingGeneration == generation) _countingGeneration = null;
    }
    if (count == null || !scope.mounted || generation != _generation) return;
    final current = state.requireValue;
    if (current.totalCount == null) {
      state = AsyncData(
        HistoryFeed(current._page.withTotal(count), current.loadStatus),
      );
    }
  }
}

final historyControllerProvider =
    AsyncNotifierProvider<HistoryController, HistoryFeed>(
      HistoryController.new,
      retry: (_, _) => null,
    );
