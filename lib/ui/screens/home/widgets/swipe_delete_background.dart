import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/note_history.dart';
import '../../../widgets/note_actions.dart';

class SwipeDeleteBackground extends StatelessWidget {
  const SwipeDeleteBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      alignment: Alignment.centerRight,
      decoration: BoxDecoration(
        color: palette.coral,
        borderRadius: BorderRadius.circular(18),
      ),
      child: const Icon(AppIcons.trash2, color: Colors.black, size: 24),
    );
  }
}

class DismissibleHistoryNote extends ConsumerStatefulWidget {
  const DismissibleHistoryNote({
    super.key,
    required this.note,
    required this.strings,
    required this.child,
  });

  final NoteHistoryEntry note;
  final AppStrings strings;
  final Widget child;

  @override
  ConsumerState<DismissibleHistoryNote> createState() =>
      _DismissibleHistoryNoteState();
}

class _DismissibleHistoryNoteState
    extends ConsumerState<DismissibleHistoryNote> {
  final _contentKey = GlobalKey();
  bool _deleting = false;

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
    if (isDesktop) return widget.child;
    final duration = AppTheme.motion(context);
    // Dismissible samples the duration when it creates its move controller.
    return Dismissible(
      key: ValueKey((widget.note.id, duration)),
      direction: DismissDirection.endToStart,
      movementDuration: duration,
      confirmDismiss: _delete,
      background: const SwipeDeleteBackground(),
      child: KeyedSubtree(key: _contentKey, child: widget.child),
    );
  }
}
