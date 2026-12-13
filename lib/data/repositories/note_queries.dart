part of 'notes_repository.dart';

/// Aggregate reads run inside the caller's transaction for a consistent snapshot.
extension _NoteQueries on NotesRepository {
  Future<TranscriptNote?> _findById(String id) async {
    final row = await (_database.select(
      _database.notesTable,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
    if (row == null) return null;
    // Each child table is indexed by (note_id, position). Merge the three
    // ordered streams in a single database round trip, without a Cartesian
    // join repeating the transcript for every to-do and key point.
    final children = await _database
        .customSelect(
          "SELECT 'point' AS kind, position, text, 0 AS done "
          'FROM note_points WHERE note_id = ?1 '
          "UNION ALL SELECT 'todo', position, text, done "
          'FROM note_todos WHERE note_id = ?1 '
          "UNION ALL SELECT 'line', position, text, 0 "
          'FROM transcript_segments WHERE note_id = ?1 ORDER BY position',
          variables: [Variable.withString(id)],
        )
        .get();
    final points = <String>[];
    final todos = <TodoItem>[];
    final lines = <TranscriptLine>[];
    for (final item in children) {
      final text = item.read<String>('text');
      switch (item.read<String>('kind')) {
        case 'line':
          lines.add(TranscriptLine(text: text));
        case 'point':
          points.add(text);
        case 'todo':
          todos.add(TodoItem(text: text, done: item.read<bool>('done')));
      }
    }
    return _fromRow(row, points, todos, lines);
  }

  Future<List<TranscriptNote>> _load() async {
    final rows = await (_database.select(
      _database.notesTable,
    )..orderBy([(table) => OrderingTerm.desc(table.createdAt)])).get();
    if (rows.isEmpty) return const [];

    final noteIds = rows.map((row) => row.id).toSet();
    final points = await (_database.select(
      _database.notePointsTable,
    )..orderBy([(table) => OrderingTerm.asc(table.position)])).get();
    final todos = await (_database.select(
      _database.noteTodosTable,
    )..orderBy([(table) => OrderingTerm.asc(table.position)])).get();
    final segments = await (_database.select(
      _database.transcriptSegmentsTable,
    )..orderBy([(table) => OrderingTerm.asc(table.position)])).get();

    final pointsByNote = _groupPoints(points, noteIds);
    final todosByNote = _groupTodos(todos, noteIds);
    final segmentsByNote = _groupSegments(segments, noteIds);
    return [
      for (final row in rows)
        _fromRow(
          row,
          pointsByNote[row.id] ?? const [],
          todosByNote[row.id] ?? const [],
          segmentsByNote[row.id] ?? const [],
        ),
    ];
  }

  TranscriptNote _fromRow(
    NotesTableData row,
    List<String> points,
    List<TodoItem> todos,
    List<TranscriptLine> segments,
  ) => TranscriptNote(
    metadata: NoteMetadata(
      id: row.id,
      title: row.title,
      speaker: row.speaker,
      source: NoteSource.fromId(row.source),
      durationSec: row.durationSec,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt),
    ),
    origins: NoteOrigins(
      asrIsLocal: row.asrIsLocal,
      summaryIsLocal: row.summaryIsLocal,
      asrName: row.asrName,
      asrSub: row.asrSub,
      llmName: row.llmName,
      llmSub: row.llmSub,
    ),
    content: NoteContent(
      gist: row.gist,
      summaryError: row.summaryError,
      points: points,
      todos: todos,
      transcript: segments,
    ),
    audioPath: row.audioPath,
    audioOwnership: AudioOwnership.fromId(row.audioOwnership),
    titleIsAiGenerated: row.titleIsAiGenerated,
  );

  Map<String, List<String>> _groupPoints(
    List<NotePointsTableData> rows,
    Set<String> noteIds,
  ) {
    final result = <String, List<String>>{};
    for (final row in rows) {
      if (noteIds.contains(row.noteId)) {
        result.putIfAbsent(row.noteId, () => []).add(row.content);
      }
    }
    return result;
  }

  Map<String, List<TodoItem>> _groupTodos(
    List<NoteTodosTableData> rows,
    Set<String> noteIds,
  ) {
    final result = <String, List<TodoItem>>{};
    for (final row in rows) {
      if (noteIds.contains(row.noteId)) {
        result
            .putIfAbsent(row.noteId, () => [])
            .add(TodoItem(text: row.content, done: row.done));
      }
    }
    return result;
  }

  Map<String, List<TranscriptLine>> _groupSegments(
    List<TranscriptSegmentsTableData> rows,
    Set<String> noteIds,
  ) {
    final result = <String, List<TranscriptLine>>{};
    for (final row in rows) {
      if (noteIds.contains(row.noteId)) {
        result
            .putIfAbsent(row.noteId, () => [])
            .add(TranscriptLine(text: row.content));
      }
    }
    return result;
  }
}
