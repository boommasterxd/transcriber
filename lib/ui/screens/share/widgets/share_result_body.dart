import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/models/transcript_note.dart';
import '../../../../services/processing/processing_profile.dart';
import '../../../../state/note_summary_controller.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/buttons.dart';
import '../../detail/widgets/note_reader.dart';

class ShareResultBody extends ConsumerWidget {
  const ShareResultBody({
    super.key,
    required this.note,
    required this.saving,
    this.automaticSummary,
    required this.onSave,
  });

  final TranscriptNote note;
  final bool saving;
  final StageInfo? automaticSummary;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final busy =
        automaticSummary != null ||
        ref.watch(noteSummaryProvider(note.id).select((phase) => phase.busy));
    return Column(
      children: [
        Expanded(
          child: NoteReader.preview(
            note: note,
            strings: strings,
            saving: saving,
            automaticSummary: automaticSummary,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
          child: saving
              ? PillButton.status(label: strings.shareSaving, onTap: null)
              : PillButton(
                  label: strings.shSave,
                  icon: Icons.bookmark_add_outlined,
                  onTap: busy ? null : onSave,
                ),
        ),
      ],
    );
  }
}
