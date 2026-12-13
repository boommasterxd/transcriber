part of 'notes_repository.dart';

extension NoteSummaryStore on NotesRepository {
  /// Only attach an answer to the original, still unsummarized transcript.
  Future<TranscriptNote?> attachOverview(
    TranscriptNote original,
    SavedOverview overview,
  ) => _database.transaction(() async {
    final current = await _findById(original.id);
    if (current == null ||
        current.hasOverview ||
        current.createdAt.millisecondsSinceEpoch !=
            original.createdAt.millisecondsSinceEpoch ||
        current.fullTranscriptText != original.fullTranscriptText) {
      return null;
    }
    final update = _database.update(_database.notesTable)
      ..where((row) => row.id.equals(original.id));
    await update.write(
      NotesTableCompanion(
        gist: Value(overview.gist),
        summaryError: const Value(null),
        summaryIsLocal: const Value(false),
        llmName: Value(overview.model),
        llmSub: Value(overview.provider),
      ),
    );
    final saved = current.withOverview((
      gist: overview.gist,
      points: overview.points.toList(),
      todos: _snapshotTodos(overview.todos),
      model: overview.model,
      provider: overview.provider,
    ));
    await _database.batch((batch) {
      batch.insertAll(
        _database.notePointsTable,
        _points(saved.id, saved.points),
      );
      batch.insertAll(_database.noteTodosTable, _todos(saved.id, saved.todos));
    });
    return saved;
  });
}

List<TodoItem> _snapshotTodos(List<TodoItem> todos) => [
  for (final item in todos) TodoItem(text: item.text, done: item.done),
];

Iterable<NotePointsTableCompanion> _points(String id, List<String> points) =>
    points.indexed.map(
      (point) => NotePointsTableCompanion.insert(
        noteId: id,
        position: point.$1,
        content: point.$2,
      ),
    );

Iterable<NoteTodosTableCompanion> _todos(String id, List<TodoItem> todos) =>
    todos.indexed.map(
      (todo) => NoteTodosTableCompanion.insert(
        noteId: id,
        position: todo.$1,
        content: todo.$2.text,
        done: todo.$2.done,
      ),
    );
