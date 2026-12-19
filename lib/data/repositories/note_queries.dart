part of 'notes_repository.dart';

/// Read each complete note from one SQLite snapshot.
extension _NoteQueries on NotesRepository {
  Future<TranscriptNote?> _findById(String id) async {
    // The single header sorts first (NULL before every non-null position).
    // Pack only that row, so even very long transcripts cross the worker
    // boundary as plain, indexed rows without any repeated metadata.
    final rows = await _database
        .customSelect(
          "SELECT 'note' AS kind, NULL AS position, "
          'json_object($_detailFields) AS text, 0 AS done FROM notes n WHERE n.id = ?1 '
          "UNION ALL SELECT 'point', position, text, 0 "
          'FROM note_points WHERE note_id = ?1 '
          "UNION ALL SELECT 'todo', position, text, done "
          'FROM note_todos WHERE note_id = ?1 '
          "UNION ALL SELECT 'line', position, text, 0 "
          'FROM transcript_segments WHERE note_id = ?1 ORDER BY position',
          variables: [Variable.withString(id)],
        )
        .get();
    if (rows.isEmpty || rows.first.read<String>('kind') != 'note') return null;
    final header = jsonDecode(rows.first.read<String>('text'));
    final row = _database.notesTable.map(header as Map<String, dynamic>);
    final points = <String>[];
    final todos = <TodoItem>[];
    final lines = <TranscriptLine>[];
    for (final item in rows.skip(1)) {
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
