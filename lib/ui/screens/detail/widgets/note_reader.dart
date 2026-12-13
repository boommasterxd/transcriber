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

/// Saved notes and unsaved shared audio use the same lazy reading surface.
/// A preview has no write actions until the user chooses to save it.
class NoteReader extends ConsumerStatefulWidget {
  const NoteReader({
    super.key,
    required this.note,
    required this.strings,
    this.onToggle,
    this.automaticSummary,
    this.saving = false,
  });

  final TranscriptNote note;
  final bool saving;
  final StageInfo? automaticSummary;
  final AppStrings strings;
  final ValueChanged<int>? onToggle;

  @override
  ConsumerState<NoteReader> createState() => _NoteReaderState();
}

class _NoteReaderState extends ConsumerState<NoteReader>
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
  double _pinnedOffset = 0;
  ScrollController? _reader;
  TranscriptNote get _note => widget.note;
  AppStrings get _strings => widget.strings;

  bool get _hasOverview => _note.hasOverview;

  @override
  void didUpdateWidget(NoteReader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_note.id != oldWidget.note.id) {
      _requestedTranscript = _transcript = false;
      _reveal.value = 1;
    } else if (_hasOverview && !oldWidget.note.hasOverview) {
      // Do not replace the paragraph under a reader who has started scrolling.
      final scroll = _reader;
      final reading = scroll != null && scroll.hasClients && scroll.offset > 1;
      _requestedTranscript = _transcript = reading;
      if (!reading && !MediaQuery.disableAnimationsOf(context)) {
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
    return FadeEdges(
      key: ValueKey(_note.id),
      topHeight: 8,
      builder: (context, controller) {
        _reader = controller;
        return CustomScrollView(
          controller: controller,
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.gutter,
                11,
                AppTheme.gutter,
                24,
              ),
              sliver: SliverMainAxisGroup(
                slivers: [
                  SliverToBoxAdapter(
                    child: MotionSize(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: _intro(phase),
                      ),
                    ),
                  ),
                  _sectionControl(context, controller, phase),
                  if (_transcript || !_hasOverview)
                    SliverFadeTransition(
                      opacity: _reveal,
                      sliver: TranscriptRows(
                        lines: _note.transcript,
                        heading: _hasOverview ? null : _strings.shTranscript,
                      ),
                    )
                  else
                    ..._overview(),
                  if (widget.onToggle != null &&
                      widget.automaticSummary == null)
                    SliverFadeTransition(
                      opacity: _reveal,
                      sliver: SliverToBoxAdapter(child: _models(context)),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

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
          child: _hasOverview
              ? AnimatedSegmentedControl(
                  options: [
                    SegmentOption(
                      _strings.overview,
                      icon: const Icon(Icons.view_agenda_outlined),
                    ),
                    SegmentOption(
                      _strings.shTranscript,
                      icon: const Icon(Icons.subject_rounded),
                    ),
                  ],
                  selectedIndex: _requestedTranscript ? 1 : 0,
                  onChanged: (index) => _select(index == 1, controller),
                )
              : _summaryAction(phase),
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
    setState(() => _transcript = transcript);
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
