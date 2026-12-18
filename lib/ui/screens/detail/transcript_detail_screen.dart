import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/fade_edges.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/platform.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/transcript_note.dart';
import '../../../services/processing/processing_profile.dart';
import '../../../state/note_detail_provider.dart';
import '../../../state/settings_controller.dart';
import '../../widgets/app_scaffold.dart';
import '../../widgets/load_failure.dart';
import '../../widgets/motion_transition.dart';
import '../../widgets/note_actions.dart';
import '../../widgets/note_export.dart';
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
    this.initialTitle,
  });

  final String noteId;
  final Widget? emptyPane;
  final ({TranscriptNote note, StageInfo summary, bool awaitingAudio})? pending;
  final TranscriptNote? initialNote;
  final String? initialTitle;

  @override
  ConsumerState<TranscriptDetailScreen> createState() =>
      _TranscriptDetailScreenState();
}

class _TranscriptDetailScreenState extends ConsumerState<TranscriptDetailScreen>
    with NoteDetailInteractionState<TranscriptDetailScreen> {
  final _reader = GlobalKey<NoteReaderState>();

  bool get _embedded => widget.emptyPane != null;

  Future<void> _delete(TranscriptNote note) async {
    final deleted = await confirmAndDeleteNote(
      context,
      ref,
      note.id,
      ref.read(stringsProvider),
    );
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
    void reload() => ref.invalidate(provider);
    final missing = note == null && !detail.isLoading && !detail.hasError;
    if (missing && _embedded) return widget.emptyPane!;
    final header = _toolbar(note, strings, detail.isLoading);
    final reader = ReaderLayout(
      singleColumnWidth: _embedded ? AppTheme.readingWidth : 744,
      builder: (_, split) => Column(
        children: [
          if (!isDesktop) header,
          if (note == null)
            Expanded(
              child: NoteDetailStatus(
                loading: detail.isLoading,
                strings: strings,
                retry: missing ? null : reload,
              ),
            )
          else ...[
            MotionReveal(
              child: detail.hasError && !detail.isLoading
                  ? ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.heightOf(context) * .32,
                      ),
                      child: FadingScrollView(
                        child: LoadFailure(
                          message: strings.noteLoadFailed,
                          strings: strings,
                          retry: reload,
                          compact: true,
                        ),
                      ),
                    )
                  : null,
            ),
            Expanded(
              child: NoteReader(
                key: _reader,
                split: split,
                note: note,
                strings: strings,
                pending: pending == null
                    ? null
                    : (
                        summary: pending.summary,
                        awaitingAudio: pending.awaitingAudio,
                      ),
                onToggle: (index) =>
                    ref.read(provider.notifier).toggleTodo(index),
              ),
            ),
          ],
        ],
      ),
    );
    final content = isDesktop
        ? Column(
            children: [
              header,
              Expanded(child: reader),
            ],
          )
        : reader;
    return _embedded ? content : AppScaffold(body: SafeArea(child: content));
  }

  Widget _toolbar(TranscriptNote? note, AppStrings strings, bool loading) =>
      DetailHeader(
        title:
            note?.title ??
            (loading ? widget.initialTitle : null) ??
            strings.shTranscript,
        strings: strings,
        copied: note != null && copiedNoteId == note.id,
        actions: (
          back: _embedded ? null : () => Navigator.of(context).maybePop(),
          save: note == null
              ? null
              : () {
                  _reader.currentState?.markReading();
                  exportTranscriptNote(context, note, strings);
                },
          share: note == null
              ? null
              : () {
                  _reader.currentState?.markReading();
                  shareNote(note);
                },
          copy: note == null
              ? null
              : () {
                  _reader.currentState?.markReading();
                  copyNote(note);
                },
          delete: widget.pending == null && note != null
              ? () => _delete(note)
              : null,
        ),
      );
}
