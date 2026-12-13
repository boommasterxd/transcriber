import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/transcript_note.dart';
import '../../../services/processing/processing_profile.dart';
import '../../../state/note_detail_provider.dart';
import '../../../state/settings_controller.dart';
import '../../widgets/app_scaffold.dart';
import 'widgets/detail_header.dart';
import 'widgets/note_detail_interactions.dart';
import 'widgets/note_detail_status.dart';
import 'widgets/note_reader.dart';
import 'widgets/reader_layout.dart';

/// Both a standalone route and the reading pane of the tablet library.
class TranscriptDetailScreen extends ConsumerStatefulWidget {
  const TranscriptDetailScreen({
    super.key,
    required this.noteId,
    this.emptyPane,
    this.pending,
    this.initialNote,
  });

  final String noteId;
  final Widget? emptyPane;
  final ({TranscriptNote note, StageInfo summary})? pending;
  final TranscriptNote? initialNote;

  @override
  ConsumerState<TranscriptDetailScreen> createState() =>
      _TranscriptDetailScreenState();
}

class _TranscriptDetailScreenState extends ConsumerState<TranscriptDetailScreen>
    with NoteDetailInteractionState<TranscriptDetailScreen> {
  final _reader = GlobalKey<NoteReaderState>();

  bool get _embedded => widget.emptyPane != null;

  Future<void> _delete(TranscriptNote note) async {
    final deleted = await confirmAndDeleteNote(note, ref.read(stringsProvider));
    if (deleted && mounted && !_embedded) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final provider = noteDetailProvider(widget.noteId);
    final pending = widget.pending;
    final detail = pending == null
        ? ref.watch(provider)
        : AsyncData<TranscriptNote?>(pending.note);
    final note =
        detail.value ??
        (detail.isLoading && !detail.hasValue ? widget.initialNote : null);
    final strings = ref.watch(stringsProvider);
    Widget status() => NoteDetailStatus(
      loading: detail.isLoading,
      strings: strings,
      retry: () => ref.invalidate(provider),
    );
    if (note == null) {
      final missing = !detail.isLoading && !detail.hasError;
      if (_embedded) return missing ? widget.emptyPane! : status();
      return AppScaffold(appBar: AppBar(), body: status());
    }
    final content = ReaderLayout(
      singleColumnWidth: _embedded ? AppTheme.readingWidth : 744,
      builder: (_, split) => Column(
        children: [
          _toolbar(note, strings),
          if (detail.hasError && !detail.isLoading) status(),
          Expanded(
            child: NoteReader(
              key: _reader,
              split: split,
              note: note,
              strings: strings,
              automaticSummary: pending?.summary,
              onToggle: (index) =>
                  ref.read(provider.notifier).toggleTodo(index),
            ),
          ),
        ],
      ),
    );
    return _embedded ? content : AppScaffold(body: SafeArea(child: content));
  }

  Widget _toolbar(TranscriptNote note, AppStrings strings) => DetailHeader(
    strings: strings,
    copied: copied,
    actions: (
      back: _embedded ? null : () => Navigator.of(context).pop(),
      share: () {
        _reader.currentState?.markReading();
        shareNote(note);
      },
      copy: () {
        _reader.currentState?.markReading();
        copyNote(note);
      },
      delete: widget.pending == null ? () => _delete(note) : null,
    ),
  );
}
