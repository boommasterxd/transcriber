import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/note_history.dart';
import '../../../../state/history_controller.dart';
import '../../../widgets/load_failure.dart';
import '../../../navigation.dart';
import '../../../widgets/motion_list.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/surfaces.dart';
import '../history_logic.dart';
import '../note_presentation.dart';
import 'note_list_item.dart';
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

  final HistoryFeed? feed;
  final HistoryController history;
  final AppStrings strings;
  final String? selectedId;
  final ValueChanged<String>? onSelect;

  @override
  Widget build(BuildContext context) {
    final window = feed;
    if (window != null && window.paged) return _pages(window);
    final groups = groupNotesByAge(
      feed?.entries ?? const [],
      now: DateTime.now(),
    );
    return SliverMainAxisGroup(
      slivers: [
        for (final period in HistoryPeriod.values)
          _group(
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
  Widget _pages(HistoryFeed window) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final notes = window.entries;
    HistoryPeriod period(int i) =>
        historyPeriod(notes[i].createdAt, now, today);
    return SliverList.builder(
      itemCount: window.offset + notes.length,
      itemBuilder: (context, index) {
        final i = index - window.offset;
        if (i < 16 && window.canLoadPrevious) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) history.loadPrevious(window);
          });
        }
        if (i < 0) return const SizedBox(height: 78);
        final group = period(i);
        final last = i == notes.length - 1 || period(i + 1) != group;
        return Column(
          key: ValueKey(notes[i].id),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (i == 0 &&
                window.loadStatus == HistoryLoadStatus.loadPreviousFailed)
              LoadFailure(
                message: strings.historyLoadFailed,
                strings: strings,
                compact: true,
                retry: () =>
                    history.loadMore(previous: true, retryFailed: true),
              ),
            if (index == 0 || i > 0 && period(i - 1) != group)
              SectionLabel(
                historyPeriodLabel(group, strings),
                padding: const EdgeInsets.fromLTRB(
                  AppTheme.gutter,
                  16,
                  AppTheme.gutter,
                  6,
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: _row(notes[i], last),
            ),
          ],
        );
      },
    );
  }

  Widget _group(HistoryPeriod period, List<NoteHistoryEntry> notes) =>
      SliverMainAxisGroup(
        key: ValueKey(period),
        slivers: [
          SliverToBoxAdapter(
            child: MotionReveal(
              child: notes.isEmpty
                  ? null
                  : SectionLabel(
                      historyPeriodLabel(period, strings),
                      padding: const EdgeInsets.fromLTRB(
                        AppTheme.gutter,
                        16,
                        AppTheme.gutter,
                        6,
                      ),
                    ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            sliver: MotionList<NoteHistoryEntry>(
              items: notes,
              identify: (note) => note.id,
              swipeToDelete: true,
              builder: (index) => _row(notes[index], index == notes.length - 1),
            ),
          ),
        ],
      );

  Widget _row(NoteHistoryEntry note, bool last) => Builder(
    builder: (context) => DismissibleHistoryNote(
      key: ValueKey(note.id),
      note: note,
      strings: strings,
      child: NoteListItem(
        note: note,
        strings: strings,
        selected: selectedId == note.id,
        isLast: last,
        onTap: () {
          FocusScope.of(context).unfocus();
          final select = onSelect;
          if (select != null) {
            select(note.id);
          } else {
            AppNavigator.openDetail(context, note.id);
          }
        },
      ),
    ),
  );
}
