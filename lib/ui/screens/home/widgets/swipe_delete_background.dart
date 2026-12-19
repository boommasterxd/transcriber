import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/hover_icon.dart';
import '../../../../data/models/note_history.dart';
import '../../../navigation.dart';
import '../../../widgets/note_actions.dart';
import 'note_list_item.dart';

class SwipeDeleteBackground extends StatelessWidget {
  const SwipeDeleteBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      alignment: Alignment.centerRight,
      decoration: palette.swipeDeleteSurface,
      child: MotionIcon(AppIcons.trash2, color: palette.onCoral, size: 24),
    );
  }
}

class DismissibleHistoryNote extends ConsumerStatefulWidget {
  const DismissibleHistoryNote({
    super.key,
    required this.note,
    required this.strings,
    required this.selected,
    required this.isLast,
    required this.onSelect,
  });

  final NoteHistoryEntry note;
  final AppStrings strings;
  final bool selected;
  final bool isLast;
  final void Function(String id, String title)? onSelect;

  @override
  ConsumerState<DismissibleHistoryNote> createState() =>
      _DismissibleHistoryNoteState();
}

class _DismissibleHistoryNoteState
    extends ConsumerState<DismissibleHistoryNote> {
  final _contentKey = GlobalKey();
  bool _deleting = false;
  NoteListItem? _item;

  // Only rebuild the rows whose presentation changed. The mounted item still
  // receives theme, locale and text scaling updates from its own context.
  @override
  void didUpdateWidget(DismissibleHistoryNote oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.note != oldWidget.note ||
        widget.strings != oldWidget.strings ||
        widget.selected != oldWidget.selected ||
        widget.isLast != oldWidget.isLast) {
      _item = null;
    }
  }

  void _open() {
    FocusScope.of(context).unfocus();
    final note = widget.note;
    final select = widget.onSelect;
    if (select != null) {
      select(note.id, note.title);
    } else {
      AppNavigator.openDetail(context, note.id, note.title);
    }
  }

  Future<bool> _delete(DismissDirection _) async {
    if (_deleting) return false;
    _deleting = true;
    try {
      await deleteNoteWithUndo(context, ref, widget.note.id, widget.strings);
      return false;
    } finally {
      _deleting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = _item ??= NoteListItem(
      note: widget.note,
      strings: widget.strings,
      selected: widget.selected,
      isLast: widget.isLast,
      onTap: _open,
    );
    if (isDesktop) return item;
    final duration = AppTheme.motion(context);
    // Dismissible samples the duration when it creates its move controller.
    return Dismissible(
      key: ValueKey((widget.note.id, duration)),
      direction: DismissDirection.endToStart,
      movementDuration: duration,
      confirmDismiss: _delete,
      background: const SwipeDeleteBackground(),
      child: KeyedSubtree(key: _contentKey, child: item),
    );
  }
}
