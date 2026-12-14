import 'package:flutter/rendering.dart' show RenderSliver;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/fade_edges.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/transcript_note.dart';
import '../../../../services/processing/processing_profile.dart';
import '../../../../state/note_summary_controller.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/segmented_control.dart';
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
    this.pending,
    this.split = false,
  }) : saving = false;

  const NoteReader.preview({
    super.key,
    required this.note,
    required this.strings,
    required this.saving,
    this.pending,
    this.split = false,
  }) : onToggle = null;

  final TranscriptNote note;
  final bool saving;
  final bool split;
  final ({StageInfo summary, bool awaitingAudio})? pending;
  StageInfo? get automaticSummary => pending?.summary;
  bool get awaitingAudio => pending?.awaitingAudio ?? false;
  final AppStrings strings;
  final ValueChanged<int>? onToggle;

  @override
  NoteReaderState createState() => NoteReaderState();
}

class NoteReaderState extends ConsumerState<NoteReader>
    with SingleTickerProviderStateMixin {
  late final _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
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
  bool _openingOverview = false;
  double _readingHeight = 0;
  StageInfo? _outgoingStatus;
  final _sectionKey = GlobalKey();
  ScrollController? _reader;
  Widget? _transcriptColumn;
  TranscriptNote get _note => widget.note;
  AppStrings get _strings => widget.strings;

  bool get _hasOverview => _note.hasOverview;

  // Read geometry on interaction or summary arrival, never on every scroll.
  RenderSliver? get _section {
    final header = _sectionKey.currentContext?.findRenderObject();
    return header is RenderSliver && header.geometry != null ? header : null;
  }

  double get _pinnedOffset => _section?.constraints.scrollOffset ?? 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!MediaQuery.disableAnimationsOf(context) || !_reveal.isAnimating) {
      return;
    }
    _reveal.value = 1;
    _openingOverview = false;
    _outgoingStatus = null;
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
    if (widget.split) return;
    if (!_hasOverview) _reading = true;
    if (_openingOverview) {
      _readingHeight = _section?.geometry?.scrollExtent ?? 0;
      _reveal.forward();
      setState(() {
        _openingOverview = false;
        _overviewReady = _requestedTranscript = true;
      });
    }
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
    if (widget.split != oldWidget.split || _note.id != oldWidget.note.id) {
      // Stop an in-flight tab switch before its delayed scroll adjustment.
      _outgoingStatus = null;
      _openingOverview = false;
      _reveal.value = 1;
      _transcript = _requestedTranscript;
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
      _readingHeight = _reading && !scrolled
          ? _section?.geometry?.scrollExtent ?? 0
          : 0;
      _requestedTranscript = _transcript = _overviewReady;
      if (!_overviewReady) _showOverview(oldWidget.automaticSummary);
    }
  }

  Future<void> _showOverview(StageInfo? previous) async {
    if (MediaQuery.disableAnimationsOf(context)) return;
    if (widget.split && previous == null) {
      _reveal.forward(from: 0);
      return;
    }
    // Keep only one selectable document mounted. A touch during the outgoing
    // fade cancels the switch before the paragraph under the finger disappears.
    _openingOverview = true;
    _transcript = !widget.split;
    _outgoingStatus = widget.split ? previous : null;
    try {
      await _reveal
          .animateBack(
            0,
            duration: const Duration(milliseconds: 130),
            curve: AppMotion.fade,
          )
          .orCancel;
    } on TickerCanceled {
      return;
    }
    if (!mounted || !_openingOverview) return;
    setState(() {
      _outgoingStatus = null;
      _openingOverview = _transcript = false;
    });
    _reveal.animateTo(
      1,
      duration: const Duration(milliseconds: 180),
      curve: AppMotion.enter,
    );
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

  Widget _fullText() => FadeEdges.builder(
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

  Widget _primaryPane(SummaryPhase phase) => FadeEdges.builder(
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _intro(phase),
                    ),
                  ),
                ),
                if (widget.split && _hasOverview && _outgoingStatus == null)
                  const SliverToBoxAdapter(child: SizedBox(height: 14))
                else
                  SelectionContainer.disabled(
                    child: SliverFadeTransition(
                      opacity: widget.split
                          ? _reveal
                          : kAlwaysCompleteAnimation,
                      sliver: _sectionControl(context, controller, phase),
                    ),
                  ),
                // Clip scrolling content at the header's actual lower edge.
                // The page gradient stays visible around the pill throughout.
                SliverClipRect(sliver: _readingContent(context)),
              ],
            ),
          ),
        ],
      );
      if (widget.split) return view;
      return _selectableTranscript(view);
    },
  );

  Widget _readingContent(BuildContext context) => SliverMainAxisGroup(
    slivers: [
      if (!widget.split && (_transcript || !_hasOverview))
        SliverFadeTransition(
          opacity: _reveal,
          sliver: TranscriptRows(
            lines: _note.transcript,
            heading: !_hasOverview || _overviewReady || _openingOverview
                ? _strings.shTranscript
                : null,
            onInteraction: markReading,
          ),
        )
      else if (_hasOverview && !_openingOverview)
        SelectionContainer.disabled(
          child: NoteOverview(
            note: _note,
            strings: _strings,
            onToggle: widget.onToggle,
            opacity: _reveal,
          ),
        ),
      if (widget.onToggle != null &&
          widget.automaticSummary == null &&
          !_openingOverview)
        SliverFadeTransition(
          opacity: _reveal,
          sliver: SliverToBoxAdapter(
            child: SelectionContainer.disabled(child: _models(context)),
          ),
        ),
    ],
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
      awaitingAudio: widget.awaitingAudio,
    ),
    if (widget.awaitingAudio || _note.audioPath != null)
      Padding(
        padding: const EdgeInsets.only(top: 16),
        child: DetailAudioPlayer(
          audioPath: _note.audioPath,
          durationSec: _note.durationSec,
        ),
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
    // Keep a touched paragraph under the finger until the reader opens the
    // overview. Otherwise retire the outgoing row as soon as its fade ends.
    final control = MotionSize(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: _overviewReady ? _readingHeight : 0,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: 1,
            child: ReaderSectionControl(
              tabs: widget.split ? null : _tabs(controller),
              action: _hasOverview && _outgoingStatus == null
                  ? null
                  : _summaryAction(phase),
            ),
          ),
        ),
      ),
    );
    if (!pin) return SliverToBoxAdapter(key: _sectionKey, child: control);
    return PinnedHeaderSliver(
      key: _sectionKey,
      child: RepaintBoundary(child: control),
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
      phase: _outgoingStatus == null ? phase : SummaryPhase.requesting,
      automaticTarget: widget.automaticSummary ?? _outgoingStatus,
      preview: widget.onToggle == null,
    );
  }

  Future<void> _select(bool transcript, ScrollController scroll) async {
    if (_openingOverview && transcript) return markReading();
    if (_requestedTranscript == transcript) return;
    final reduced = MediaQuery.disableAnimationsOf(context);
    setState(() => _requestedTranscript = transcript);
    if (!reduced) {
      try {
        await _reveal
            .animateBack(
              0,
              duration: const Duration(milliseconds: 115),
              curve: AppMotion.fade,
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
      _reveal.animateTo(
        1,
        duration: const Duration(milliseconds: 190),
        curve: AppMotion.enter,
      );
    }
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
