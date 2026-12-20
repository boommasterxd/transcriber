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
import 'note_list_item.dart';
import 'swipe_delete_background.dart';

class TranscriptHistory extends StatefulWidget {
  const TranscriptHistory({
    super.key,
    required this.feed,
    required this.history,
    required this.strings,
    required this.onSelect,
    required this.selectedId,
  });

  final HistoryFeed? feed;
  final HistoryController history;
  final AppStrings strings;
  final String? selectedId;
  final void Function(String id, String title)? onSelect;

  @override
  State<TranscriptHistory> createState() => _TranscriptHistoryState();
}

class _TranscriptHistoryState extends State<TranscriptHistory>
    with SingleTickerProviderStateMixin {
  static const _margin = EdgeInsets.symmetric(horizontal: 10);
  static const _inset = 4.0;
  AnimationController? _prepend;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) _prepend?.value = 1;
  }

  @override
  void didUpdateWidget(TranscriptHistory oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.feed;
    final next = widget.feed;
    if (old?.entries.firstOrNull?.id == next?.entries.firstOrNull?.id) return;
    _prepend?.value = 1;
    // A refresh can replace a full page with another of the same length.
    // Only animate a real prepend at the start, never a page moving in.
    if (old == null ||
        next == null ||
        !next.paged ||
        old.offset != 0 ||
        next.offset != 0 ||
        next.entries.length < 2 ||
        next.entries[1].id != old.entries.firstOrNull?.id ||
        MediaQuery.disableAnimationsOf(context)) {
      return;
    }
    final clock = _prepend ??= AnimationController(
      vsync: this,
      duration: AppMotion.expand,
    );
    clock.forward(from: 0);
  }

  @override
  void dispose() {
    _prepend?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final window = widget.feed;
    // Mount the first real list with its rows already in place.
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
    void requestPrevious(BuildContext context) {
      requested = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        requested = false;
        if (context.mounted) {
          widget.history.loadAdjacent(window, previous: true);
        }
      });
    }

    return SliverList.builder(
      itemCount: window.offset + notes.length,
      itemBuilder: (context, index) {
        final i = index - window.offset;
        if (i < 16 && window.canLoadPrevious && !requested) {
          requestPrevious(context);
        }
        if (i < 0) return const SizedBox(height: 78);
        final group = period(i);
        final first = index == 0 || i > 0 && period(i - 1) != group;
        final last = i == notes.length - 1 || period(i + 1) != group;
        final entry = Column(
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
        final clock = _prepend;
        if (index != 0 || clock == null) return entry;
        return motionListRow(clock, entry);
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
              growFirst: (widget.feed?.entries.length ?? 0) > 1,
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
    historyPeriodLabel(period, widget.strings),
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
    child: widget.feed?.previewId == note.id
        ? NoteListItem(
            note: note,
            strings: widget.strings,
            selected: true,
            isLast: last,
            onTap: null,
          )
        : DismissibleHistoryNote(
            note: note,
            strings: widget.strings,
            selected: widget.selectedId == note.id,
            isLast: last,
            onSelect: widget.onSelect,
          ),
  );
}
