import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/transcript_note.dart';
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
    this.onToggle,
    this.saving = false,
  });

  final TranscriptNote note;
  final bool saving;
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
  TranscriptNote get _note => widget.note;
  AppStrings get _strings => widget.strings;

  bool get _hasOverview => _note.hasOverview;

  @override
  void didUpdateWidget(NoteReader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_note.id != oldWidget.note.id) {
      _transcript = false;
      _reveal.value = 1;
    } else if (_hasOverview && !oldWidget.note.hasOverview) {
      _transcript = false;
      if (!MediaQuery.disableAnimationsOf(context)) _reveal.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final phase = ref.watch(noteSummaryProvider(_note.id));
    return FadeEdges(
      key: ValueKey(_note.id),
      topHeight: 8,
      builder: (context, controller) => CustomScrollView(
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
                SliverList.list(children: _intro(phase)),
                if (_hasOverview) _switcher(context, controller),
                if (_transcript || !_hasOverview)
                  TranscriptRows(
                    lines: _note.transcript,
                    heading: _hasOverview ? null : _strings.shTranscript,
                  )
                else
                  ..._overview(),
                if (widget.onToggle != null)
                  SliverToBoxAdapter(child: _models(context)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _intro(SummaryPhase phase) => [
    NoteTitle(note: _note, strings: _strings, preview: widget.onToggle == null),
    if (_note.audioPath case final path?) ...[
      const SizedBox(height: 16),
      DetailAudioPlayer(audioPath: path, durationSec: _note.durationSec),
    ],
    if (_note.summaryError case final error?
        when phase == SummaryPhase.idle) ...[
      const SizedBox(height: 18),
      SummaryFailureNotice(error: error, strings: _strings),
    ],
    if (!_hasOverview &&
        !widget.saving &&
        _note.transcript.any((line) => line.text.trim().isNotEmpty)) ...[
      const SizedBox(height: 14),
      SummaryAction(
        note: _note,
        phase: phase,
        preview: widget.onToggle == null,
      ),
    ],
    SizedBox(height: _hasOverview ? 10 : 24),
  ];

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
            padding: const EdgeInsets.only(top: 8, bottom: 16),
            child: AnimatedSegmentedControl(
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
              selectedIndex: _transcript ? 1 : 0,
              onChanged: (index) {
                if (offset > 0) {
                  controller.jumpTo(
                    (controller.offset - offset).clamp(0, double.infinity),
                  );
                }
                setState(() => _transcript = index == 1);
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
