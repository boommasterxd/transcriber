import 'transcript_note.dart';

// Bound the escaped SQLite pattern even for pasted text and long graphemes.
String historySearchInput(String text) =>
    text.length <= 1024 ? text : String.fromCharCodes(text.runes.take(1024));

/// History keeps only a short excerpt, never entire child collections.
final class NoteHistoryEntry with NoteDisplayMetadata {
  const NoteHistoryEntry({
    required this.metadata,
    required this.origins,
    required this.todoCount,
    this.preview = '',
    this.titleIsAiGenerated,
  });

  factory NoteHistoryEntry.fromNote(TranscriptNote note) => NoteHistoryEntry(
    metadata: note.metadata,
    origins: note.origins,
    todoCount: note.todos.length,
    titleIsAiGenerated: note.titleIsAiGenerated,
    preview: transcriptPreview(
      note.transcript
          .take(previewSegments)
          .map(
            (line) => String.fromCharCodes(line.text.runes.take(previewLength)),
          )
          .join(' '),
    ),
  );

  @override
  final NoteMetadata metadata;
  @override
  final NoteOrigins origins;
  static const previewLength = 160;
  static const previewSegments = 4;
  static final _spaces = RegExp(r'\s+');

  static String transcriptPreview(String text) => String.fromCharCodes(
    text.replaceAll(_spaces, ' ').trim().runes.take(previewLength),
  );

  final String preview;
  final int todoCount;
  final bool? titleIsAiGenerated;
}

/// Stable boundary for descending creation date and ID ordering.
final class HistoryCursor {
  const HistoryCursor({required this.createdAt, required this.id});

  factory HistoryCursor.fromEntry(NoteHistoryEntry entry) =>
      HistoryCursor(createdAt: entry.createdAt, id: entry.id);

  final DateTime createdAt;
  final String id;
}

final class HistoryPage {
  const HistoryPage({
    required this.entries,
    required this.hasNext,
    required this.hasPrevious,
    required this.filter,
    required this.revision,
    this.totalCount,
  });

  final List<NoteHistoryEntry> entries;
  final bool hasNext;
  final bool hasPrevious;
  final String filter;
  final int revision;
  final int? totalCount;

  HistoryPage withTotal(int total) => HistoryPage(
    entries: entries,
    hasNext: hasNext,
    hasPrevious: hasPrevious,
    filter: filter,
    revision: revision,
    totalCount: total,
  );
}
