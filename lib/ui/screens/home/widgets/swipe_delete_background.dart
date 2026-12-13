import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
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
      child: const Icon(
        Icons.delete_outline_rounded,
        color: Colors.black,
        size: 24,
      ),
    );
  }
}

class DismissibleHistoryNote extends ConsumerWidget {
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
  Widget build(BuildContext context, WidgetRef ref) {
    return Dismissible(
      key: ValueKey(note.id),
      direction: DismissDirection.endToStart,
      movementDuration: AppTheme.motion(context, 180),
      confirmDismiss: (_) async {
        await deleteNoteWithUndo(context, ref, note.id, strings);
        return false;
      },
      background: const SwipeDeleteBackground(),
      child: child,
    );
  }
}
