import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/models/transcript_note.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/note_export.dart';

mixin NoteDetailInteractionState<T extends ConsumerStatefulWidget>
    on ConsumerState<T> {
  String? copiedNoteId;
  Timer? _copyTimer;

  @override
  void dispose() {
    _copyTimer?.cancel();
    super.dispose();
  }

  Future<void> copyNote(TranscriptNote note) async {
    final success = await copyTranscriptText(
      context,
      note.fullTranscriptText,
      ref.read(stringsProvider),
    );
    if (!mounted || !success) return;
    setState(() => copiedNoteId = note.id);
    _copyTimer?.cancel();
    _copyTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => copiedNoteId = null);
    });
  }

  Future<void> shareNote(TranscriptNote note) =>
      shareTranscriptNote(context, note, ref.read(stringsProvider));
}
