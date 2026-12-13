import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/transcript_note.dart';
import '../../../../services/processing/processing_profile.dart';
import '../../../../state/note_summary_controller.dart';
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
    required this.onToggle,
    this.split = false,
    this.automaticSummary,
  }) : saving = false;

  const NoteReader.preview({
    super.key,
    required this.note,
    required this.strings,
    required this.saving,
    this.split = false,
    this.automaticSummary,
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
  bool _reading = false;
  bool _overviewReady = false;
  TranscriptNote get _note => widget.note;
  AppStrings get _strings => widget.strings;

  bool get _hasOverview => _note.hasOverview;

  void markReading() {
    if (!_hasOverview) _reading = true;
  }

  @override
  void didUpdateWidget(NoteReader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_note.id != oldWidget.note.id) {
      _transcript = _reading = _overviewReady = false;
      _reveal.value = 1;
    } else if (_hasOverview && !oldWidget.note.hasOverview) {
      _transcript = _overviewReady = _reading;
      if (!MediaQuery.disableAnimationsOf(context)) _reveal.forward(from: 0);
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
        Expanded(child: _pane(phase)),
        if (widget.split) Expanded(child: _pane(phase, fullText: true)),
      ],
    );
  }

  Widget _pane(SummaryPhase phase, {bool fullText = false}) {
    return FadeEdges(
      key: ValueKey(_note.id),
      topHeight: 8,
      builder: (context, controller) =>
          NotificationListener<ScrollNotification>(
            onNotification: (event) {
              if (event.depth == 0 &&
                  (event is ScrollUpdateNotification ||
                      event is ScrollStartNotification &&
                          event.dragDetails != null)) {
                markReading();
              }
              return false;
            },
            child: CustomScrollView(
              controller: controller,
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    fullText ? AppTheme.gutter / 2 : AppTheme.gutter,
                    11,
                    widget.split && !fullText
                        ? AppTheme.gutter / 2
                        : AppTheme.gutter,
                    24,
                  ),
                  sliver: fullText
                      ? _transcriptRows(fullText: true)
                      : SliverMainAxisGroup(
                          slivers: _primarySections(context, controller, phase),
                        ),
                ),
              ],
            ),
          ),
    );
  }

  List<Widget> _primarySections(
    BuildContext context,
    ScrollController controller,
    SummaryPhase phase,
  ) => [
    SliverList.list(children: _intro(phase)),
    _sectionControl(context, controller, phase),
    if (!widget.split && (_transcript || !_hasOverview))
      _transcriptRows()
    else if (_hasOverview)
      ..._overview(),
    if (widget.onToggle != null && widget.automaticSummary == null)
      SliverToBoxAdapter(child: _models(context)),
  ];

  Widget _transcriptRows({bool fullText = false}) => TranscriptRows(
    key: ValueKey(_note.id),
    lines: _note.transcript,
    heading: fullText || !_hasOverview ? _strings.shTranscript : null,
    onInteraction: markReading,
  );

  List<Widget> _intro(SummaryPhase phase) => [
    NoteTitle(
      note: _note,
      strings: _strings,
      preview: widget.onToggle == null || widget.automaticSummary != null,
    ),
    if (_note.audioPath case final path?) ...[
      const SizedBox(height: 16),
      DetailAudioPlayer(audioPath: path, durationSec: _note.durationSec),
    ],
    if (_note.summaryError case final error?
        when phase == SummaryPhase.idle) ...[
      const SizedBox(height: 18),
      SummaryFailureNotice(error: error, strings: _strings),
    ],
  ];

  Widget _sectionControl(
    BuildContext context,
    ScrollController controller,
    SummaryPhase phase,
  ) {
    if (_hasOverview && !widget.split) return _switcher(context, controller);
    final hasAction =
        !widget.saving &&
        !_hasOverview &&
        (widget.automaticSummary != null ||
            _note.transcript.any((line) => line.text.trim().isNotEmpty));
    return SliverToBoxAdapter(
      child: Padding(
        padding: EdgeInsets.only(top: hasAction ? 14 : 0, bottom: 24),
        child: hasAction
            ? SummaryAction(
                note: _note,
                phase: phase,
                preview: widget.onToggle == null,
                automaticTarget: widget.automaticSummary,
              )
            : null,
      ),
    );
  }

  /// Keep the switch in reach on long notes. Each tab starts at its first
  /// paragraph without jumping the whole reader back to the title.
  Widget _switcher(BuildContext context, ScrollController controller) {
    final pin =
        MediaQuery.heightOf(context) >= 440 &&
        MediaQuery.textScalerOf(context).scale(14) <= 21;
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final offset = constraints.scrollOffset;
        final control = ColoredBox(
          color: pin && offset > 0 ? context.palette.bg : Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.only(top: 18, bottom: 16),
            child: AnimatedSegmentedControl(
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
              selectedIndex: _transcript ? 1 : 0,
              onChanged: (index) {
                final transcript = index == 1;
                if (_transcript == transcript) return;
                if (offset > 0) {
                  controller.jumpTo(
                    (controller.offset - offset).clamp(0, double.infinity),
                  );
                }
                setState(() {
                  _transcript = transcript;
                  if (!_transcript) _overviewReady = false;
                });
              },
            ),
          ),
        );
        return pin
            ? PinnedHeaderSliver(child: control)
            : SliverToBoxAdapter(child: control);
      },
    );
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
