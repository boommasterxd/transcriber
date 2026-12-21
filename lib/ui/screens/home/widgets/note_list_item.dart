import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/hover_icon.dart';
import '../../../../core/utils/formatting.dart';
import '../../../../data/models/note_history.dart';
import '../../../widgets/keyboard_action_target.dart';
import '../../../widgets/note_source_mark.dart';
import '../../../widgets/selection_track.dart';
import '../../../widgets/transcript_title.dart';
import '../note_presentation.dart';
import 'note_context_menu.dart';

/// The transcript excerpt and timestamp help distinguish similar titles.
class NoteListItem extends StatelessWidget {
  const NoteListItem({
    super.key,
    required this.note,
    required this.strings,
    required this.onTap,
    required this.isLast,
    required this.selected,
  });

  final NoteHistoryEntry note;
  final AppStrings strings;
  final VoidCallback? onTap;
  final bool isLast;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(isDesktop ? 12 : 20);
    final compact = MediaQuery.textScalerOf(context).scale(17) > 22;
    final open = onTap;
    return MergeSemantics(
      child: Semantics(
        selected: selected,
        label: noteSourceLabel(note.source, strings),
        child: open == null
            ? SelectionTarget(
                selected: selected,
                radius: radius,
                child: _row(context, radius, compact, false),
              )
            : NoteContextMenu(
                id: note.id,
                strings: strings,
                onOpen: open,
                builder: (menuOpen) => Tooltip(
                  triggerMode: TooltipTriggerMode.manual,
                  message: note.modelShort,
                  child: SelectionTarget(
                    selected: selected,
                    radius: radius,
                    child: KeyboardActionTarget.row(
                      radius: radius,
                      onTap: open,
                      child: _row(context, radius, compact, menuOpen),
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _row(
    BuildContext context,
    BorderRadius radius,
    bool compact,
    bool menuOpen,
  ) {
    final inset = isDesktop ? 8.0 : 10.0;
    final mark = isDesktop ? 32.0 : 44.0;
    final gap = isDesktop ? 10.0 : 14.0;
    return Material(
      color: menuOpen ? Theme.of(context).hoverColor : Colors.transparent,
      borderRadius: radius,
      animationDuration: AppTheme.motion(context),
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: inset,
              vertical: isDesktop ? 8 : 13,
            ),
            child: Row(
              children: [
                if (!compact) ...[
                  NoteSourceMark(
                    source: note.source,
                    selected: selected,
                    size: mark,
                  ),
                  SizedBox(width: gap),
                ],
                Expanded(child: _NoteText(note: note)),
                const SizedBox(width: 10),
                _NoteStats(note: note, strings: strings),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: inset),
            child: AnimatedOpacity(
              curve: AppMotion.fade,
              opacity: isLast || selected ? 0 : 1,
              duration: AppTheme.motion(context),
              child: const Divider(height: 1),
            ),
          ),
        ],
      ),
    );
  }
}

class _NoteText extends StatelessWidget {
  const _NoteText({required this.note});

  final NoteHistoryEntry note;
  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TranscriptTitle(note.title, style: type.titleMedium),
        SizedBox(height: isDesktop ? 2 : 4),
        if (note.preview.isNotEmpty)
          Text(
            note.preview,
            style: type.bodySmall?.copyWith(color: context.palette.ink),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        Text(
          noteTimestamp(context, note.createdAt),
          style: type.bodySmall,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class _NoteStats extends StatelessWidget {
  const _NoteStats({required this.note, required this.strings});

  final NoteHistoryEntry note;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Text(
        formatDuration(note.durationSec),
        style: AppTheme.mono(
          color: context.palette.muted,
          size: isDesktop ? 13 : 14,
          weight: FontWeight.w500,
        ),
      ),
      if (note.todoCount > 0) ...[
        SizedBox(height: isDesktop ? 2 : 5),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            MotionIcon(
              AppIcons.listChecks,
              size: 17,
              color: context.palette.accentDeep,
            ),
            const SizedBox(width: 3),
            Text(
              '${note.todoCount}',
              semanticsLabel: strings.todoLabel(note.todoCount),
              style: TextStyle(
                color: context.palette.accentDeep,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ],
    ],
  );
}
