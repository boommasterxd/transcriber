import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/note_history.dart';
import '../../../../state/history_controller.dart';
import '../../../widgets/motion_list.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/surfaces.dart';
import '../history_logic.dart';
import '../note_presentation.dart';
import 'swipe_delete_background.dart';

class TranscriptHistory extends StatelessWidget {
  const TranscriptHistory({
    super.key,
    required this.feed,
    required this.history,
    required this.strings,
    required this.onSelect,
    required this.selectedId,
  });

  static const _margin = EdgeInsets.symmetric(horizontal: 10);
  static const _inset = 4.0;

  final HistoryFeed? feed;
  final HistoryController history;
  final AppStrings strings;
  final String? selectedId;
  final void Function(String id, String title)? onSelect;

  @override
  Widget build(BuildContext context) {
    final window = feed;
    // Mount the first real list with its rows already in place. Only edits to
    // an existing group should play the insertion and dismissal transitions.
    if (window == null) return const SliverToBoxAdapter();
    if (window.paged) return _pages(context, window);
    final groups = groupNotesByAge(window.entries, now: DateTime.now());
    return SliverMainAxisGroup(
      slivers: [
        for (final period in HistoryPeriod.values)
          _group(
            context,
            period,
            groups
                    .where((group) => group.period == period)
                    .firstOrNull
                    ?.notes ??
                const [],
          ),
      ],
    );
  }

  // Preserve absolute sliver indices when a page leaves memory. Flutter
  // retains the visible children and their actual (variable) layout offsets.
  Widget _pages(BuildContext context, HistoryFeed window) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final notes = window.entries;
    HistoryPeriod period(int i) =>
        historyPeriod(notes[i].createdAt, now, today);
    var requested = false;
    return SliverList.builder(
      itemCount: window.offset + notes.length,
      itemBuilder: (context, index) {
        final i = index - window.offset;
        if (i < 16 && window.canLoadPrevious && !requested) {
          requested = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            requested = false;
            if (context.mounted) history.loadAdjacent(window, previous: true);
          });
        }
        if (i < 0) return const SizedBox(height: 78);
        final group = period(i);
        final first = index == 0 || i > 0 && period(i - 1) != group;
        final last = i == notes.length - 1 || period(i + 1) != group;
        return Column(
          key: ValueKey(notes[i].id),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (first) _heading(group),
            Padding(
              padding: _margin,
              child: DecoratedBox(
                decoration: context.palette.cardSlice(first: first, last: last),
                child: _row(notes[i], first: first, last: last),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _group(
    BuildContext context,
    HistoryPeriod period,
    List<NoteHistoryEntry> notes,
  ) => SliverMainAxisGroup(
    key: ValueKey(period),
    slivers: [
      SliverToBoxAdapter(
        child: MotionReveal(child: notes.isEmpty ? null : _heading(period)),
      ),
      SliverPadding(
        padding: _margin,
        sliver: SurfaceCard.sliver(
          context,
          padding: EdgeInsets.zero,
          slivers: [
            MotionList<NoteHistoryEntry>(
              items: notes,
              identify: (note) => note.id,
              swipeToDelete: !isDesktop,
              builder: (index) => _row(
                notes[index],
                first: index == 0,
                last: index == notes.length - 1,
              ),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _heading(HistoryPeriod period) => SectionLabel(
    historyPeriodLabel(period, strings),
    padding: const EdgeInsets.fromLTRB(AppTheme.gutter, 16, AppTheme.gutter, 6),
  );

  Widget _row(
    NoteHistoryEntry note, {
    required bool first,
    required bool last,
  }) => Padding(
    key: ValueKey(note.id),
    padding: EdgeInsets.fromLTRB(
      _inset,
      first ? _inset : 0,
      _inset,
      last ? _inset : 0,
    ),
    child: DismissibleHistoryNote(
      note: note,
      strings: strings,
      selected: selectedId == note.id,
      isLast: last,
      onSelect: onSelect,
    ),
  );
}
