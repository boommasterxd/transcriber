import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/transcript_note.dart';
import '../../../services/processing/processing_profile.dart';
import '../../../state/note_detail_provider.dart';
import '../../../state/notes_controller.dart';
import '../../../state/settings_controller.dart';
import '../../widgets/app_scaffold.dart';
import '../../widgets/buttons.dart';
import '../../widgets/load_failure.dart';
import '../../widgets/motion_transition.dart';
import '../../widgets/navigation_title.dart';
import 'widgets/detail_header.dart';
import 'widgets/note_detail_interactions.dart';
import 'widgets/note_detail_status.dart';
import 'widgets/note_reader.dart';

/// Both a standalone route and the reading pane of the tablet library.
class TranscriptDetailScreen extends ConsumerStatefulWidget {
  const TranscriptDetailScreen({
    super.key,
    required this.noteId,
    this.emptyPane,
    this.pending,
  });

  final String noteId;
  final ({TranscriptNote note, StageInfo target})? pending;
  final Widget? emptyPane;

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
    // A just-committed note is already in the local write cache. Keep the
    // reader mounted while the peer revision check completes.
    final note =
        detail.value ??
        (detail.isLoading && !detail.hasValue
            ? ref.read(notesControllerProvider.notifier).byId(widget.noteId)
            : null);
    final strings = ref.watch(stringsProvider);
    void reload() => ref.invalidate(provider);
    if (note == null) {
      final missing = !detail.isLoading && !detail.hasError;
      final status = MotionPane(
        value: (missing, detail.isLoading),
        child: missing && _embedded
            ? widget.emptyPane!
            : NoteDetailStatus(
                loading: detail.isLoading,
                strings: strings,
                retry: missing ? null : reload,
              ),
      );
      if (_embedded) return status;
      return AppScaffold(
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 5),
                child: Row(
                  children: [
                    IconCircleButton(
                      icon: Icons.arrow_back_ios_new_rounded,
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                    const SizedBox(width: 14),
                    Expanded(child: NavigationTitle(strings.shTranscript)),
                  ],
                ),
              ),
              Expanded(child: status),
            ],
          ),
        ),
      );
    }
    final warning = MotionReveal(
      child: detail.hasError && !detail.isLoading
          ? ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .32,
              ),
              child: SingleChildScrollView(
                child: LoadFailure(
                  message: strings.noteLoadFailed,
                  strings: strings,
                  retry: reload,
                  compact: true,
                ),
              ),
            )
          : null,
    );
    final reader = _layout(note, strings, warning);
    return _embedded ? reader : AppScaffold(body: SafeArea(child: reader));
  }

  Widget _layout(TranscriptNote note, AppStrings strings, Widget warning) {
    final toolbar = _toolbar(note, strings);
    return LayoutBuilder(
      builder: (context, bounds) {
        // Keep at least 420 dp per column at normal type size. A larger
        // screen must not bypass the reading width at large text scales.
        final available = bounds.maxWidth.clamp(0.0, AppTheme.readingWidth * 2);
        final textSize = MediaQuery.textScalerOf(context).scale(16);
        final split = available >= 840 && available >= 840 * textSize / 16;
        final limit = split
            ? available
            : _embedded
            ? AppTheme.readingWidth
            : 744.0;
        final reader = NoteReader(
          key: _reader,
          split: split,
          note: note,
          strings: strings,
          automaticSummary: widget.pending?.target,
          onToggle: (index) =>
              ref.read(noteDetailProvider(note.id).notifier).toggleTodo(index),
        );
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: limit),
            child: Column(
              children: [
                toolbar,
                warning,
                Expanded(
                  child: _embedded
                      ? reader
                      : MotionPane(value: note.id, enter: true, child: reader),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _toolbar(TranscriptNote note, AppStrings strings) => DetailHeader(
    title: note.title,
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
