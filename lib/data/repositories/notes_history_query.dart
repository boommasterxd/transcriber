import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../database/history_search_schema.dart';
import '../models/note_history.dart';
import '../models/transcript_note.dart';

/// Fetch the excerpt in the page query using the (note_id, position) key.
final class NotesHistoryQuery {
  NotesHistoryQuery(this.database);

  // Common terms use ordered postings instead of sorting a large FTS result.
  static const _indexedCandidateLimit = 512;
  static const _candidates =
      'WITH matches AS MATERIALIZED (SELECT rowid FROM notes_title_search '
      'WHERE notes_title_search MATCH ? LIMIT ${_indexedCandidateLimit + 1}) ';

  static const _overflow =
      '(SELECT count(*) FROM matches) > $_indexedCandidateLimit';
  final AppDatabase database;
  bool? _indexed;
  _HistorySnapshot? _last;

  Future<HistoryPage> load({
    String query = '',
    HistoryCursor? cursor,
    bool previous = false,
    int limit = 50,
  }) async {
    if (limit < 1 || limit > 50) {
      throw RangeError.range(limit, 1, 50, 'limit');
    }
    if (previous && cursor == null) {
      throw ArgumentError('Previous pages require a cursor');
    }
    final text = normalizeTitleSearch(historySearchInput(query));
    var filter = await _pagePlan(text);
    var rows = await _readPage(filter, cursor, previous, limit);
    if (filter.fullText && rows.first.read<bool>('overflow')) {
      // The bounded match set was incomplete. Use ordered postings instead.
      filter = _titleFilter(text);
      rows = await _readPage(filter, cursor, previous, limit);
    }
    final revision = rows.first.read<int>('revision');
    _indexed = rows.first.read<bool>('title_index');
    final hasMore = rows.length > limit;
    final entries = rows.first.readNullable<String>('id') == null
        ? const <NoteHistoryEntry>[]
        : rows.take(limit).map(_entry).toList();
    final cached = _cachedFilter(text, revision);
    final total = cursor == null && !hasMore ? entries.length : cached?.total;
    _last = (plan: filter, revision: revision, total: total);
    return HistoryPage(
      entries: List.unmodifiable(previous ? entries.reversed : entries),
      hasNext: previous ? cursor != null : hasMore,
      hasPrevious: previous ? hasMore : cursor != null,
      filter: filter.text,
      revision: revision,
      totalCount: total,
    );
  }

  Future<_HistoryFilter> _pagePlan(String text) async {
    final last = _last?.plan;
    if (last != null && last.text == text) return last;
    if (text.runes.take(3).length < 3) return _titleFilter(text);
    // Title index support is fixed when the database schema is created.
    _indexed ??= (await _readSnapshot()).read<bool>('title_index');
    return _titleFilter(text, fullText: _indexed!);
  }

  // Read the revision and the entries in one SQLite snapshot. The singleton
  // also supplies the revision for an empty page. Limit the ordered index
  // scan before joining, so the outer sort never sees more than 51 rows.
  Future<List<QueryRow>> _readPage(
    _HistoryFilter filter,
    HistoryCursor? cursor,
    bool previous,
    int limit,
  ) {
    final order = filter.indexedTerms ? 'p' : 'n';
    final clauses = [...filter.clauses];
    final variables = [...filter.variables];
    if (cursor != null) {
      final comparison = previous ? '>' : '<';
      clauses.add('($order.created_at, $order.id) $comparison (?, ?)');
      variables.addAll([
        Variable(cursor.createdAt.millisecondsSinceEpoch),
        Variable(cursor.id),
      ]);
    }
    final where = _where(clauses);
    final direction = previous ? 'ASC' : 'DESC';
    final overflow = filter.fullText ? '$_overflow AS overflow, ' : '';
    return database
        .customSelect(
          '${filter.fullText ? _candidates : ''}'
          'SELECT h.revision, h.title_index, ${overflow}page.* '
          'FROM notes_history_state h LEFT JOIN ('
          'SELECT n.id, n.title, n.speaker, n.source, n.duration_sec, '
          'n.created_at, n.asr_is_local, n.summary_is_local, n.asr_name, '
          'n.asr_sub, n.llm_name, n.llm_sub, n.title_is_ai_generated, '
          "(SELECT group_concat(fragment, ' ') FROM ("
          'SELECT substr(s.text, 1, ${NoteHistoryEntry.previewLength}) AS fragment '
          'FROM transcript_segments s WHERE s.note_id = n.id '
          'ORDER BY s.position LIMIT ${NoteHistoryEntry.previewSegments})) AS preview, '
          '(SELECT COUNT(*) FROM note_todos t WHERE t.note_id = n.id) AS todo_count '
          'FROM ${filter.source} $where '
          'ORDER BY $order.created_at $direction, $order.id $direction LIMIT ?'
          ') page ON TRUE ORDER BY page.created_at $direction, page.id $direction',
          variables: [...variables, Variable(limit + 1)],
        )
        .get();
  }

  Future<QueryRow> _readSnapshot() => database
      .customSelect('SELECT revision, title_index FROM notes_history_state')
      .getSingle();

  _HistorySnapshot? _cachedFilter(String text, int revision) {
    final last = _last;
    return last != null && last.revision == revision && last.plan.text == text
        ? last
        : null;
  }

  Future<int?> loadTotal(HistoryPage page) async {
    final last = _cachedFilter(page.filter, page.revision);
    if (last?.total != null) {
      final current = await _readSnapshot();
      return current.read<int>('revision') == page.revision
          ? last?.total
          : null;
    }
    final filter = last?.plan ?? _titleFilter(page.filter);
    final row = await database
        .customSelect(
          '${filter.fullText ? _candidates : ''}'
          'SELECT (SELECT COUNT(*) FROM ${filter.countSource} '
          '${_where(filter.clauses)}) AS total '
          'FROM notes_history_state WHERE revision = ?',
          variables: [...filter.variables, Variable(page.revision)],
        )
        .getSingleOrNull();
    if (row == null) return null;
    final total = row.read<int>('total');
    if (last != null && _last == last) {
      _last = (plan: filter, revision: page.revision, total: total);
    }
    return total;
  }

  _HistoryFilter _titleFilter(String filter, {bool fullText = false}) {
    filter = historySearchInput(filter);
    if (filter.isEmpty) return _HistoryFilter(filter, [], []);
    final escaped = filter.replaceAllMapped(
      RegExp(r'[\\%_]'),
      (match) => '\\${match[0]}',
    );
    const literal = "n.title_search LIKE ? ESCAPE '\\'";
    if (!fullText) {
      final term = String.fromCharCodes(filter.runes.take(2));
      return _HistoryFilter(
        filter,
        ['p.term = ?', if (term != filter) literal],
        [Variable(term), if (term != filter) Variable('%$escaped%')],
      );
    }
    final phrase = '"${filter.replaceAll('"', '""')}"';
    return _HistoryFilter(
      filter,
      [
        'n.rowid IN (SELECT rowid FROM matches WHERE NOT ($_overflow))',
        literal,
      ],
      [Variable(phrase), Variable('%$escaped%')],
      fullText: true,
    );
  }

  String _where(List<String> clauses) =>
      clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')}';

  NoteHistoryEntry _entry(QueryRow row) => NoteHistoryEntry(
    metadata: NoteMetadata(
      id: row.read<String>('id'),
      title: row.read<String>('title'),
      speaker: row.read<String>('speaker'),
      source: NoteSource.fromId(row.read<String>('source')),
      durationSec: row.read<int>('duration_sec'),
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        row.read<int>('created_at'),
      ),
    ),
    origins: NoteOrigins(
      asrIsLocal: row.read<bool>('asr_is_local'),
      summaryIsLocal: row.read<bool>('summary_is_local'),
      asrName: row.read<String>('asr_name'),
      asrSub: row.read<String>('asr_sub'),
      llmName: row.read<String>('llm_name'),
      llmSub: row.read<String>('llm_sub'),
    ),
    preview: NoteHistoryEntry.transcriptPreview(
      row.readNullable<String>('preview') ?? '',
    ),
    todoCount: row.read<int>('todo_count'),
    titleIsAiGenerated: row.readNullable<bool>('title_is_ai_generated'),
  );
}

typedef _HistorySnapshot = ({_HistoryFilter plan, int revision, int? total});

final class _HistoryFilter {
  _HistoryFilter(
    this.text,
    this.clauses,
    this.variables, {
    this.fullText = false,
  });

  final String text;
  final List<String> clauses;
  final List<Variable> variables;
  final bool fullText;
  bool get indexedTerms => text.isNotEmpty && !fullText;
  String get source => indexedTerms
      ? 'title_terms p CROSS JOIN notes n ON n.id = p.id'
      : 'notes n';
  String get countSource =>
      indexedTerms && clauses.length == 1 ? 'title_terms p' : source;
}
