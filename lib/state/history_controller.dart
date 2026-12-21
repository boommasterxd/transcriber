import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database/history_search_schema.dart';
import '../data/models/note_history.dart';
import '../data/repositories/notes_repository.dart';
import 'providers.dart';

enum HistoryLoadStatus {
  idle,
  loadingMore,
  loadingPrevious,
  loadPreviousFailed,
  loadMoreFailed,
}

final class HistoryFeed {
  const HistoryFeed(
    this._page, [
    this.loadStatus = HistoryLoadStatus.idle,
    this.offset = 0,
    this.previewId,
  ]);

  final HistoryPage _page;
  final HistoryLoadStatus loadStatus;
  final String? previewId;

  // Presentation only. Pagination and revision checks use the original page.
  HistoryFeed withPreview(NoteHistoryEntry entry) {
    if (offset != 0 ||
        _page.filter.isNotEmpty ||
        entries.any((row) => row.id == entry.id)) {
      return this;
    }
    return HistoryFeed(
      HistoryPage(
        entries: [entry, ...entries],
        hasNext: _page.hasNext,
        hasPrevious: false,
        filter: _page.filter,
        revision: _page.revision,
        totalCount: totalCount == null ? null : totalCount! + 1,
      ),
      loadStatus,
      offset,
      entry.id,
    );
  }

  List<NoteHistoryEntry> get entries => _page.entries;
  int? get totalCount => _page.totalCount;

  bool get canLoadMore => _page.hasNext && loadStatus == HistoryLoadStatus.idle;

  static const capacity = 200;
  final int offset;
  bool get paged => offset > 0 || _page.hasNext || entries.length > 50;
  bool get canLoadPrevious =>
      _page.hasPrevious && loadStatus == HistoryLoadStatus.idle;

  HistoryFeed _withStatus(HistoryLoadStatus status) =>
      HistoryFeed(_page, status, offset);

  HistoryFeed _merge(HistoryPage next, bool previous) {
    final extra = next.entries;
    final overflow = (entries.length + extra.length - capacity).clamp(
      0,
      entries.length,
    );
    final items = previous
        ? extra.followedBy(entries.take(entries.length - overflow))
        : entries.skip(overflow).followedBy(extra);
    return HistoryFeed(
      HistoryPage(
        entries: List.unmodifiable(items),
        hasNext: previous ? _page.hasNext || overflow > 0 : next.hasNext,
        hasPrevious: previous
            ? next.hasPrevious
            : _page.hasPrevious || overflow > 0,
        filter: next.filter,
        revision: next.revision,
        totalCount: totalCount ?? next.totalCount,
      ),
      HistoryLoadStatus.idle,
      previous ? offset - extra.length : offset + overflow,
    );
  }
}

/// Keeps a bounded window of metadata and loads the exact total separately.
class HistoryController extends AsyncNotifier<HistoryFeed> {
  String _query = '';
  int _generation = 0;
  int? _countingGeneration;

  String get query => _query;

  HistoryFeed? feedForQuery(AsyncValue<HistoryFeed> value) {
    final feed = value.value;
    return feed?._page.filter == normalizeTitleSearch(_query) ? feed : null;
  }

  @override
  Future<HistoryFeed> build() async {
    _generation++;
    final repository = ref.read(notesRepositoryProvider);
    listenSelf((_, next) => _ensureTotal(repository, next));
    return HistoryFeed(await repository.loadHistoryPage(query: _query));
  }

  void search(String input) {
    final query = historySearchInput(input);
    final changed = normalizeTitleSearch(query) != normalizeTitleSearch(_query);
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

  void loadAdjacent(HistoryFeed? window, {bool previous = false}) {
    if (window != null && ref.mounted && identical(state.value, window)) {
      unawaited(loadMore(previous: previous));
    }
  }

  Future<void> loadMore({
    bool retryFailed = false,
    bool previous = false,
  }) async {
    final feed = feedForQuery(state);
    if (state.isLoading || feed == null || feed.entries.isEmpty) return;
    final failure = previous
        ? HistoryLoadStatus.loadPreviousFailed
        : HistoryLoadStatus.loadMoreFailed;
    final available = previous ? feed.canLoadPrevious : feed.canLoadMore;
    if (!available && !(retryFailed && feed.loadStatus == failure)) return;

    final generation = _generation;
    final scope = ref;
    final repository = scope.read(notesRepositoryProvider);
    state = AsyncData(
      feed._withStatus(
        previous
            ? HistoryLoadStatus.loadingPrevious
            : HistoryLoadStatus.loadingMore,
      ),
    );
    final result = await AsyncValue.guard(
      () => repository.loadHistoryPage(
        query: feed._page.filter,
        previous: previous,
        cursor: HistoryCursor.fromEntry(
          previous ? feed.entries.first : feed.entries.last,
        ),
      ),
    );
    if (!scope.mounted || generation != _generation) return;
    final current = state.requireValue;
    final next = result.value;
    if (next == null) {
      state = AsyncData(current._withStatus(failure));
    } else if (next.revision != current._page.revision) {
      retry();
    } else {
      state = AsyncData(current._merge(next, previous));
    }
  }

  void _ensureTotal(NotesRepository repository, AsyncValue<HistoryFeed> value) {
    final feed = value.asData?.value;
    if (value.isLoading ||
        feed == null ||
        // Search replaces the count label. Keep exact totals on demand only.
        feed._page.filter.isNotEmpty ||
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
        HistoryFeed(
          current._page.withTotal(count),
          current.loadStatus,
          current.offset,
        ),
      );
    }
  }
}

final historyControllerProvider =
    AsyncNotifierProvider<HistoryController, HistoryFeed>(
      HistoryController.new,
      retry: (_, _) => null,
    );
