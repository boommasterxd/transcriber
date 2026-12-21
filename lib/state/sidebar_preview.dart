import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/note_history.dart';
import 'history_controller.dart';
import 'notes_controller.dart';
import 'processing_controller.dart';

/// Mirror the reader while summarizing, then bridge the first history refresh.
/// A share preview needs explicit confirmation and never enters this feed.
final sidebarPreviewProvider = Provider.autoDispose<NoteHistoryEntry?>((ref) {
  final processing = ref.watch(processingControllerProvider);
  final draft = processing.preview;
  if (draft != null && processing.previewInLibrary) {
    return NoteHistoryEntry.fromNote(draft);
  }
  final saved = processing.result;
  if (saved == null ||
      !ref.watch(historyControllerProvider.select((page) => page.isLoading))) {
    return null;
  }
  final latest = ref.watch(
    notesControllerProvider.select((notes) => notes.firstOrNull),
  );
  if (latest == null || latest.id != saved.id) return null;
  return NoteHistoryEntry.fromNote(latest);
});
