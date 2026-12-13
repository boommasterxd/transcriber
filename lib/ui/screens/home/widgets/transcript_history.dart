import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../navigation.dart';
import '../../../widgets/surfaces.dart';
import '../history_logic.dart';
import '../note_presentation.dart';
import 'note_list_item.dart';
import 'swipe_delete_background.dart';

class TranscriptHistory extends StatelessWidget {
  const TranscriptHistory({
    super.key,
    required this.groups,
    required this.strings,
    required this.onSelect,
    required this.selectedId,
  });

  final List<HistoryGroup> groups;
  final AppStrings strings;
  final String? selectedId;
  final ValueChanged<String>? onSelect;

  @override
  Widget build(BuildContext context) => SliverMainAxisGroup(
    slivers: [
      for (final group in groups) ...[
        SliverToBoxAdapter(
          child: SectionLabel(
            historyPeriodLabel(group.period, strings),
            padding: const EdgeInsets.fromLTRB(
              AppTheme.gutter,
              16,
              AppTheme.gutter,
              6,
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          sliver: SliverList.builder(
            itemCount: group.notes.length,
            itemBuilder: (context, index) {
              final note = group.notes[index];
              final select = onSelect;
              return DismissibleHistoryNote(
                key: ValueKey(note.id),
                note: note,
                strings: strings,
                child: NoteListItem(
                  note: note,
                  strings: strings,
                  selected: selectedId == note.id,
                  isLast: index == group.notes.length - 1,
                  onTap: () {
                    FocusScope.of(context).unfocus();
                    if (select != null) {
                      select(note.id);
                    } else {
                      AppNavigator.openDetail(context, note.id);
                    }
                  },
                ),
              );
            },
          ),
        ),
      ],
    ],
  );
}
