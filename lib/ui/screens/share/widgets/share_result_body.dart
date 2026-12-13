import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/models/transcript_note.dart';
import '../../../../state/note_summary_controller.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/buttons.dart';
import '../../detail/widgets/note_reader.dart';

class ShareResultBody extends ConsumerWidget {
  const ShareResultBody({
    super.key,
    required this.note,
    required this.saving,
    required this.onSave,
  });

  final TranscriptNote note;
  final bool saving;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final busy = ref.watch(noteSummaryProvider(note.id)).busy;
    return Column(
      children: [
        Expanded(
          child: NoteReader(note: note, strings: strings, saving: saving),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
          child: PillButton.status(
            label: saving ? strings.shareSaving : strings.shSave,
            icon: Icons.bookmark_add_outlined,
            onTap: saving || busy ? null : onSave,
          ),
        ),
      ],
    );
  }
}
