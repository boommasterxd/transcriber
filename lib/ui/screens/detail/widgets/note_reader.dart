import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/transcript_note.dart';
import '../../../../services/processing/processing_profile.dart';
import '../../../../state/note_summary_controller.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/segmented_control.dart';
import '../../../widgets/surfaces.dart';
import 'detail_audio_player.dart';
import 'detail_transcript_block.dart';
import 'note_content_widgets.dart';
import 'note_title.dart';
import 'processed_with_card.dart';
import 'summary_action.dart';
import 'summary_failure_notice.dart';
import 'transcript_selection.dart';

/// Saved notes and unsaved shared audio use the same lazy reading surface.
/// A preview has no write actions until the user chooses to save it.
class NoteReader extends ConsumerStatefulWidget {
  const NoteReader({
    super.key,
    required this.note,
    required this.strings,
    required this.onToggle,
    this.automaticSummary,
    this.split = false,
  }) : saving = false;

  const NoteReader.preview({
    super.key,
    required this.note,
    required this.strings,
    required this.saving,
    this.automaticSummary,
    this.split = false,
  }) : onToggle = null;

  final TranscriptNote note;
  final bool saving;
  final bool split;
  final StageInfo? automaticSummary;
  final AppStrings strings;
  final ValueChanged<int>? onToggle;

  @override
  NoteReaderState createState() => NoteReaderState();
}

class NoteReaderState extends ConsumerState<NoteReader>
    with SingleTickerProviderStateMixin {
  late final _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 540),
    value: 1,
  );

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  bool _transcript = false;
  bool _requestedTranscript = false;
  bool _reading = false;
  bool _overviewReady = false;
  double _pinnedOffset = 0;
  ScrollController? _reader;
  Widget? _transcriptColumn;
  TranscriptNote get _note => widget.note;
  AppStrings get _strings => widget.strings;

  bool get _hasOverview => _note.hasOverview;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!MediaQuery.disableAnimationsOf(context) || !_reveal.isAnimating) {
      return;
    }
    _reveal.value = 1;
    if (_transcript == _requestedTranscript) return;
    _transcript = _requestedTranscript;
    if (!_transcript) _overviewReady = false;
    final scroll = _reader;
    if (scroll == null || !scroll.hasClients || _pinnedOffset <= 0) return;
    final target = (scroll.offset - _pinnedOffset).clamp(0.0, double.infinity);
    final id = _note.id;
    final tab = _transcript;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          _note.id == id &&
          _requestedTranscript == tab &&
          _reader == scroll &&
          scroll.hasClients &&
          !widget.split) {
        scroll.jumpTo(target.clamp(0.0, scroll.position.maxScrollExtent));
      }
    });
  }

  // User intent outlives a clipboard confirmation or a scroll back to the top.
  // There is nothing to repaint until the overview actually becomes available.
  void markReading() {
    if (!widget.split && !_hasOverview) _reading = true;
  }

  @override
  void didUpdateWidget(NoteReader oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Summary progress and task edits only affect the left viewport.
    if (!widget.split ||
        _note.id != oldWidget.note.id ||
        !identical(_note.transcript, oldWidget.note.transcript) ||
        _strings != oldWidget.strings) {
      _transcriptColumn = null;
    }
    if (widget.split != oldWidget.split) {
      // Stop an in-flight tab switch before its delayed scroll adjustment.
      _reveal.value = 1;
      _transcript = _requestedTranscript;
      _pinnedOffset = 0;
      _overviewReady = false;
    }
    if (_note.id != oldWidget.note.id) {
      _reading = _overviewReady = false;
      _requestedTranscript = _transcript = false;
      _reveal.value = 1;
    } else if (_hasOverview && !oldWidget.note.hasOverview) {
      final scroll = _reader;
      final scrolled = scroll != null && scroll.hasClients && scroll.offset > 1;
      _overviewReady = !widget.split && (_reading || scrolled);
      _requestedTranscript = _transcript = _overviewReady;
      if (!_overviewReady && !MediaQuery.disableAnimationsOf(context)) {
        _reveal.duration = const Duration(milliseconds: 450);
        _reveal.forward(from: 0);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final phase = widget.automaticSummary == null
        ? ref.watch(noteSummaryProvider(_note.id))
        : SummaryPhase.requesting;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: _primaryPane(phase)),
        if (widget.split) Expanded(child: _transcriptColumn ??= _fullText()),
      ],
    );
  }

  Widget _fullText() => FadeEdges(
    key: ValueKey(_note.id),
    topHeight: 8,
    builder: (_, controller) => _selectableTranscript(
      CustomScrollView(
        controller: controller,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AppTheme.gutter / 2,
              11,
              AppTheme.gutter,
              24,
            ),
            sliver: TranscriptRows(
              lines: _note.transcript,
              heading: _strings.shTranscript,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _primaryPane(SummaryPhase phase) => FadeEdges(
    key: ValueKey(_note.id),
    topHeight: 8,
    builder: (context, controller) {
      _reader = controller;
      final view = CustomScrollView(
        controller: controller,
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              AppTheme.gutter,
              11,
              widget.split ? AppTheme.gutter / 2 : AppTheme.gutter,
              24,
            ),
            sliver: SliverMainAxisGroup(
              slivers: [
                SelectionContainer.disabled(
                  child: SliverToBoxAdapter(
                    child: MotionSize(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: _intro(phase),
                      ),
                    ),
                  ),
                ),
                if (widget.split && _hasOverview)
                  const SliverToBoxAdapter(child: SizedBox(height: 18))
                else
                  SelectionContainer.disabled(
                    child: _sectionControl(context, controller, phase),
                  ),
                if (!widget.split && (_transcript || !_hasOverview))
                  SliverFadeTransition(
                    opacity: _reveal,
                    sliver: TranscriptRows(
                      lines: _note.transcript,
                      heading: _hasOverview ? null : _strings.shTranscript,
                      onInteraction: markReading,
                    ),
                  )
                else if (_hasOverview)
                  for (final section in _overview())
                    SelectionContainer.disabled(child: section),
                if (widget.onToggle != null && widget.automaticSummary == null)
                  SliverFadeTransition(
                    opacity: _reveal,
                    sliver: SliverToBoxAdapter(
                      child: SelectionContainer.disabled(
                        child: _models(context),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
      if (widget.split) return view;
      return _selectableTranscript(view);
    },
  );

  Widget _selectableTranscript(Widget view) => TranscriptSelection(
    onInteraction: markReading,
    fullText: () => _note.fullTranscriptText,
    strings: _strings,
    child: view,
  );

  List<Widget> _intro(SummaryPhase phase) => [
    NoteTitle(
      note: _note,
      strings: _strings,
      preview: widget.onToggle == null,
      pending: widget.automaticSummary != null,
    ),
    MotionReveal(
      child: switch (_note.audioPath) {
        final path? => Padding(
          padding: const EdgeInsets.only(top: 16),
          child: DetailAudioPlayer(
            audioPath: path,
            durationSec: _note.durationSec,
          ),
        ),
        null => null,
      },
    ),
    MotionReveal(
      child: switch ((_note.summaryError, phase)) {
        (final error?, SummaryPhase.idle) => Padding(
          padding: const EdgeInsets.only(top: 18),
          child: SummaryFailureNotice(error: error, strings: _strings),
        ),
        _ => null,
      },
    ),
  ];

  /// The progress row and reader tabs use the same slot. Build the controls
  /// once per state change, not on every pixel of a pinned header scroll.
  Widget _sectionControl(
    BuildContext context,
    ScrollController controller,
    SummaryPhase phase,
  ) {
    final pin =
        (_hasOverview || widget.automaticSummary != null) &&
        MediaQuery.heightOf(context) >= 440 &&
        MediaQuery.textScalerOf(context).scale(14) <= 21;
    final control = MotionSize(
      child: MotionSwap(
        value: _hasOverview,
        alignment: Alignment.topCenter,
        child: Padding(
          padding: EdgeInsets.only(
            top: _hasOverview ? 18 : 14,
            bottom: _hasOverview ? 16 : 24,
          ),
          child: _hasOverview ? _tabs(controller) : _summaryAction(phase),
        ),
      ),
    );
    // The builder still tracks the current offset for tab changes. Reuse the
    // sliver until pinning actually changes, including during a fling.
    Widget pinned(Color color) => PinnedHeaderSliver(
      child: RepaintBoundary(
        child: ColoredBox(color: color, child: control),
      ),
    );
    final regular = pin
        ? pinned(Colors.transparent)
        : SliverToBoxAdapter(child: control);
    final sticky = pin ? pinned(context.palette.bg) : regular;
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        _pinnedOffset = constraints.scrollOffset;
        return _pinnedOffset > 0 ? sticky : regular;
      },
    );
  }

  Widget _tabs(ScrollController controller) => Builder(
    builder: (context) => AnimatedSegmentedControl(
      options: [
        SegmentOption(
          _strings.overview,
          hasUpdate: _overviewReady,
          semanticLabel: _overviewReady ? _strings.overviewReady : null,
          icon: const Icon(Icons.view_agenda_outlined),
        ),
        SegmentOption(
          _strings.shTranscript,
          icon: const Icon(Icons.subject_rounded),
        ),
      ],
      selectedIndex: _requestedTranscript ? 1 : 0,
      onChanged: (index) {
        if (index == 0) {
          final region = context
              .findAncestorStateOfType<SelectableRegionState>();
          region?.hideToolbar();
          region?.clearSelection();
        }
        _select(index == 1, controller);
      },
    ),
  );

  Widget _summaryAction(SummaryPhase phase) {
    if (widget.saving ||
        !_note.transcript.any((line) => line.text.trim().isNotEmpty)) {
      return const SizedBox.shrink();
    }
    return SummaryAction(
      note: _note,
      phase: phase,
      automaticTarget: widget.automaticSummary,
      preview: widget.onToggle == null,
    );
  }

  Future<void> _select(bool transcript, ScrollController scroll) async {
    if (_requestedTranscript == transcript) return;
    final reduced = MediaQuery.disableAnimationsOf(context);
    setState(() => _requestedTranscript = transcript);
    if (!reduced) {
      try {
        await _reveal
            .animateBack(
              0,
              duration: const Duration(milliseconds: 100),
              curve: Curves.easeIn,
            )
            .orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted || _requestedTranscript != transcript) return;
    // Realign only while the paragraphs are invisible. The pinned control and
    // audio player remain in the same viewport, even on very long transcripts.
    final offset = _pinnedOffset;
    if (offset > 0 && scroll.hasClients) {
      scroll.jumpTo((scroll.offset - offset).clamp(0, double.infinity));
    }
    setState(() {
      _transcript = transcript;
      if (!transcript) _overviewReady = false;
    });
    if (reduced) {
      _reveal.value = 1;
    } else {
      _reveal.duration = const Duration(milliseconds: 210);
      _reveal.forward();
    }
  }

  List<Widget> _overview() {
    final ai = _note.hasAiGeneratedSummary;
    final todos = _note.todos;
    final sections = <Widget>[
      if (_note.gist.isNotEmpty)
        NoteSummary(
          label: ai
              ? _strings.aiGeneratedSummary
              : _strings.unknownSummaryOrigin,
          text: _note.gist,
          generated: ai,
        ),
      if (_note.points.isNotEmpty) ...[
        NoteHeading(ai ? _strings.aiGeneratedPoints : _strings.shPoints),
        NoteKeyPoints(points: _note.points),
        const SliverToBoxAdapter(child: SizedBox(height: 10)),
      ],
      if (todos.isNotEmpty) ...[
        NoteHeading(
          ai ? _strings.aiGeneratedActions : _strings.shActions,
          counter: widget.onToggle == null
              ? null
              : '${todos.where((item) => item.done).length} / ${todos.length}',
        ),
        NoteTodos(todos: todos, onToggle: widget.onToggle),
      ],
    ];
    return [
      for (final (index, section) in sections.indexed)
        SliverFadeTransition(
          opacity: _reveal.drive(
            CurveTween(
              curve: Interval(
                (index * .08).clamp(0, .45),
                1,
                curve: Curves.easeOutCubic,
              ),
            ),
          ),
          sliver: section,
        ),
    ];
  }

  Widget _models(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: ExpansionTile(
      expansionAnimationStyle: AppTheme.expansionMotion(context),
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding: const EdgeInsets.symmetric(horizontal: 2),
      iconColor: context.palette.muted,
      textColor: context.palette.muted,
      collapsedTextColor: context.palette.muted,
      leading: Icon(Icons.tune_rounded, size: 18, color: context.palette.muted),
      title: Text(
        _strings.processedWith,
        style: Theme.of(context).textTheme.titleSmall,
      ),
      children: [ProcessedWithCard(note: _note, strings: _strings)],
    ),
  );
}
