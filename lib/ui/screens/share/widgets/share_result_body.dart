import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/transcript_note.dart';
import '../../../../services/processing/processing_profile.dart';
import '../../../../state/note_summary_controller.dart';
import '../../../../state/settings_controller.dart';
import '../../../widgets/buttons.dart';
import '../../detail/widgets/note_reader.dart';
import '../../detail/widgets/reader_layout.dart';

class ShareResultBody extends ConsumerWidget {
  const ShareResultBody({
    super.key,
    required this.note,
    required this.saving,
    required this.onSave,
    this.automaticSummary,
  });

  final TranscriptNote note;
  final bool saving;
  final VoidCallback onSave;
  final StageInfo? automaticSummary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final busy =
        automaticSummary != null ||
        ref.watch(noteSummaryProvider(note.id).select((phase) => phase.busy));
    return Column(
      children: [
        Expanded(
          child: ReaderLayout(
            singleColumnWidth: AppTheme.readingWidth,
            builder: (_, split) => NoteReader.preview(
              note: note,
              strings: strings,
              saving: saving,
              split: split,
              automaticSummary: automaticSummary,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppTheme.readingWidth,
              ),
              child: PillButton.status(
                label: saving ? strings.shareSaving : strings.shSave,
                icon: Icons.bookmark_add_outlined,
                onTap: saving || busy ? null : onSave,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
